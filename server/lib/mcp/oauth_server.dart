import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'client_metadata.dart';
import 'token_signer.dart';

final _log = Logger('oauth');

/// - **Trust split**: `/oauth/authorize` and the personal-token route sit
///   behind the identity proxy; metadata, registration, token and `/mcp`
///   must bypass it and rely on signed tokens alone.
/// - **State**: stateless except the in-process set of redeemed codes, so a
///   code can be replayed once per extra server instance within its TTL.
class OAuthServer {
  OAuthServer({
    required this.signer,
    required this.publicUrl,
    ClientMetadataDocuments? clientDocuments,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _clientDocuments =
           clientDocuments ?? ClientMetadataDocuments(clock: clock);

  static const scope = 'flashcards';
  static const accessTokenTtl = Duration(hours: 1);
  static const refreshTokenTtl = Duration(days: 30);
  static const personalTokenTtl = Duration(days: 365);
  static const _codeTtl = Duration(minutes: 5);
  static const _consentTtl = Duration(minutes: 10);

  final TokenSigner signer;
  final Uri publicUrl;
  final DateTime Function() _clock;
  final ClientMetadataDocuments _clientDocuments;
  final _redeemedCodeExpiry = <String, int>{};

  String get resource => _url('/mcp');

  String get resourceMetadataUrl =>
      _url('/.well-known/oauth-protected-resource');

  /// Owner email of a valid access token for [resource], else null.
  String? userOf(String accessToken) {
    final claims = signer.verify(accessToken, 'access', now: _clock());
    if (claims == null || claims['aud'] != resource) return null;
    return claims['sub'] as String?;
  }

  String mintPersonalToken(String user) => _accessToken(user, personalTokenTtl);

  static const publicPaths = {
    '.well-known/oauth-protected-resource',
    '.well-known/oauth-protected-resource/mcp',
    '.well-known/oauth-authorization-server',
    'oauth/register',
    'oauth/token',
  };

  /// Adds [publicPaths], which must stay reachable without the identity proxy.
  void addPublicRoutes(Router router) => router
    ..get('/.well-known/oauth-protected-resource', _resourceMetadata)
    ..get('/.well-known/oauth-protected-resource/mcp', _resourceMetadata)
    ..get('/.well-known/oauth-authorization-server', _serverMetadata)
    ..post('/oauth/register', _register)
    ..post('/oauth/token', _token);

  /// Expects `request.context['user']`, set by the identity middleware.
  Future<Response> authorize(Request request) async {
    final user = request.context['user'] as String;
    return switch (request.method) {
      'GET' => await _consentPage(user, request.url.queryParameters),
      'POST' => _decide(
        user,
        Uri.splitQueryString(await request.readAsString()),
      ),
      _ => Response(405),
    };
  }

  Response _resourceMetadata(Request _) => _json({
    'resource': resource,
    'authorization_servers': [_issuer],
    'bearer_methods_supported': ['header'],
    'scopes_supported': [scope],
  });

  Response _serverMetadata(Request _) => _json({
    'issuer': _issuer,
    'authorization_endpoint': _url('/oauth/authorize'),
    'token_endpoint': _url('/oauth/token'),
    'registration_endpoint': _url('/oauth/register'),
    'response_types_supported': ['code'],
    'grant_types_supported': ['authorization_code', 'refresh_token'],
    'code_challenge_methods_supported': ['S256'],
    'token_endpoint_auth_methods_supported': ['none'],
    'client_id_metadata_document_supported': true,
    'authorization_response_iss_parameter_supported': true,
    'scopes_supported': [scope],
  });

  /// RFC 7591. The client id is a signed copy of the registration, so
  /// redirect URIs cannot be altered after registration.
  Future<Response> _register(Request request) async {
    final Object? registration;
    try {
      registration = jsonDecode(await request.readAsString());
    } on FormatException {
      return _registrationError('request body must be JSON');
    }
    if (registration is! Map<String, dynamic>) {
      return _registrationError('request body must be a JSON object');
    }
    final redirectUris = registration['redirect_uris'];
    if (redirectUris is! List ||
        redirectUris.isEmpty ||
        redirectUris.length > 10 ||
        !redirectUris.every(
          (u) => u is String && ClientMetadataDocuments.isAllowedRedirect(u),
        )) {
      return _registrationError(
        'redirect_uris must list https or loopback http URLs',
        code: 'invalid_redirect_uri',
      );
    }
    final rawName = registration['client_name'];
    final clientName = rawName is String && rawName.trim().isNotEmpty
        ? _truncate(rawName.trim(), 100)
        : 'MCP client';
    final clientId = signer.sign('client', {
      'name': clientName,
      'redirect_uris': redirectUris,
    }, now: _clock());
    return _json({
      'client_id': clientId,
      'client_id_issued_at': _clock().millisecondsSinceEpoch ~/ 1000,
      'client_name': clientName,
      'redirect_uris': redirectUris,
      'grant_types': ['authorization_code', 'refresh_token'],
      'response_types': ['code'],
      'token_endpoint_auth_method': 'none',
    }, 201);
  }

  /// Https client ids are Client ID Metadata Documents; anything else must be
  /// a client id signed by [_register].
  Future<OAuthClient?> _client(String clientId) async {
    if (ClientMetadataDocuments.isDocumentClientId(clientId)) {
      return _clientDocuments.resolve(clientId);
    }
    final registration = signer.verify(clientId, 'client');
    if (registration == null) return null;
    return OAuthClient(
      name: registration['name'] as String,
      redirectUris: (registration['redirect_uris'] as List).cast<String>(),
    );
  }

  Future<Response> _consentPage(String user, Map<String, String> query) async {
    final OAuthClient? client;
    try {
      client = await _client(query['client_id'] ?? '');
    } on ClientMetadataException catch (e) {
      _log.warning('refused client ${query['client_id']}: ${e.message}');
      return _page('Unknown client', _escape(e.message), 400);
    }
    final redirectUri = query['redirect_uri'];
    if (client == null) {
      return _page('Unknown client', 'Register the client again.', 400);
    }
    if (redirectUri == null ||
        !client.redirectUris.any((r) => _redirectMatches(r, redirectUri))) {
      return _page(
        'Invalid redirect',
        'The redirect URI is not registered for this client.',
        400,
      );
    }
    final state = query['state'];
    String? failure;
    if (query['response_type'] != 'code') {
      failure = 'unsupported_response_type';
    } else if (query['code_challenge_method'] != 'S256' ||
        (query['code_challenge'] ?? '').length < 43) {
      failure = 'invalid_request';
    } else if (query['resource'] case final requested?
        when requested != resource) {
      failure = 'invalid_target';
    }
    if (failure != null) {
      return _redirect(redirectUri, {'error': failure, 'state': ?state});
    }
    final consent = signer.sign(
      'consent',
      {
        'sub': user,
        'cid': _clientDigest(query['client_id']!),
        'redirect_uri': redirectUri,
        'challenge': query['code_challenge'],
        'state': ?state,
      },
      ttl: _consentTtl,
      now: _clock(),
    );
    final clientName = _escape(client.name);
    final redirectHost = _escape(Uri.parse(redirectUri).host);
    final origin = switch (client.documentHost) {
      final host? => 'published by <code>${_escape(host)}</code>, ',
      null => '',
    };
    return _page(
      'Connect ${client.name}',
      '<p><b>$clientName</b> (${origin}returns to <code>$redirectHost</code>) '
          'asks to '
          'read, add, edit and remove the flashcards of '
          '<b>${_escape(user)}</b>.</p>'
          '<form method="post">'
          '<input type="hidden" name="consent" value="${_escape(consent)}">'
          '<button name="decision" value="allow">Allow</button> '
          '<button name="decision" value="deny">Deny</button>'
          '</form>',
    );
  }

  Response _decide(String user, Map<String, String> form) {
    final consent = signer.verify(
      form['consent'] ?? '',
      'consent',
      now: _clock(),
    );
    if (consent == null || consent['sub'] != user) {
      return _page(
        'Expired',
        'Start the connection again from your client.',
        400,
      );
    }
    final redirectUri = consent['redirect_uri'] as String;
    final state = consent['state'] as String?;
    if (form['decision'] != 'allow') {
      return _redirect(redirectUri, {
        'error': 'access_denied',
        'state': ?state,
      });
    }
    final code = signer.sign(
      'code',
      {
        'sub': user,
        'cid': consent['cid'],
        'redirect_uri': redirectUri,
        'challenge': consent['challenge'],
        'jti': _nonce(),
      },
      ttl: _codeTtl,
      now: _clock(),
    );
    return _redirect(redirectUri, {
      'code': code,
      'state': ?state,
      'iss': _issuer,
    });
  }

  Future<Response> _token(Request request) async {
    final form = Uri.splitQueryString(await request.readAsString());
    return switch (form['grant_type']) {
      'authorization_code' => _exchangeCode(form),
      'refresh_token' => _refresh(form),
      _ => _tokenError('unsupported_grant_type'),
    };
  }

  Response _exchangeCode(Map<String, String> form) {
    final code = signer.verify(form['code'] ?? '', 'code', now: _clock());
    final clientId = form['client_id'];
    final verifier = form['code_verifier'];
    if (code == null ||
        clientId == null ||
        verifier == null ||
        code['cid'] != _clientDigest(clientId) ||
        code['redirect_uri'] != form['redirect_uri'] ||
        code['challenge'] != _s256(verifier) ||
        !_redeem(code)) {
      return _tokenError('invalid_grant');
    }
    return _issueTokens(code['sub'] as String, clientId);
  }

  Response _refresh(Map<String, String> form) {
    final refresh = signer.verify(
      form['refresh_token'] ?? '',
      'refresh',
      now: _clock(),
    );
    final clientId = form['client_id'];
    if (refresh == null ||
        clientId == null ||
        refresh['cid'] != _clientDigest(clientId)) {
      return _tokenError('invalid_grant');
    }
    return _issueTokens(refresh['sub'] as String, clientId);
  }

  Response _issueTokens(String user, String clientId) => _json(
    {
      'access_token': _accessToken(user, accessTokenTtl),
      'token_type': 'Bearer',
      'expires_in': accessTokenTtl.inSeconds,
      'refresh_token': signer.sign(
        'refresh',
        {'sub': user, 'cid': _clientDigest(clientId)},
        ttl: refreshTokenTtl,
        now: _clock(),
      ),
      'scope': scope,
    },
    200,
    {'cache-control': 'no-store'},
  );

  String _accessToken(String user, Duration ttl) => signer.sign(
    'access',
    {'sub': user, 'aud': resource, 'scope': scope},
    ttl: ttl,
    now: _clock(),
  );

  bool _redeem(Map<String, dynamic> code) {
    final nowSeconds = _clock().millisecondsSinceEpoch ~/ 1000;
    _redeemedCodeExpiry.removeWhere((_, expiresAt) => expiresAt <= nowSeconds);
    final jti = code['jti'] as String;
    if (_redeemedCodeExpiry.containsKey(jti)) return false;
    _redeemedCodeExpiry[jti] = code['exp'] as int;
    return true;
  }

  String get _issuer => _url('');

  String _url(String path) => publicUrl
      .replace(path: '${publicUrl.path.replaceAll(RegExp(r'/$'), '')}$path')
      .toString();

  /// Exact match, except that a loopback http redirect may use any port
  /// (RFC 8252 §7.3), since native clients bind an ephemeral one.
  static bool _redirectMatches(String registered, String requested) {
    if (registered == requested) return true;
    final r = Uri.tryParse(registered);
    final q = Uri.tryParse(requested);
    if (r == null || q == null) return false;
    return r.scheme == 'http' &&
        q.scheme == 'http' &&
        const {'localhost', '127.0.0.1', '::1'}.contains(r.host) &&
        r.host == q.host &&
        r.path == q.path &&
        r.query == q.query;
  }

  static String _clientDigest(String clientId) => base64Url
      .encode(sha256.convert(utf8.encode(clientId)).bytes)
      .substring(0, 22);

  static String _s256(String verifier) => base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');

  static String _nonce() {
    final random = Random.secure();
    return base64Url
        .encode([for (var i = 0; i < 16; i++) random.nextInt(256)])
        .replaceAll('=', '');
  }

  static String _truncate(String text, int maxLength) =>
      text.length <= maxLength ? text : text.substring(0, maxLength);

  static String _escape(String text) => const HtmlEscape().convert(text);

  static Response _redirect(String redirectUri, Map<String, String> params) {
    final target = Uri.parse(redirectUri);
    return Response.found(
      target.replace(queryParameters: {...target.queryParameters, ...params}),
    );
  }

  static Response _registrationError(
    String description, {
    String code = 'invalid_client_metadata',
  }) => _json({'error': code, 'error_description': description}, 400);

  static Response _tokenError(String code) =>
      _json({'error': code}, 400, {'cache-control': 'no-store'});

  static Response _page(String title, String body, [int status = 200]) =>
      Response(
        status,
        body:
            '<!DOCTYPE html><html><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width">'
            '<title>${_escape(title)}</title><style>'
            'body{font:16px system-ui;max-width:32rem;margin:4rem auto;padding:0 1rem;'
            'background:#1c1b19;color:#ece8e1}button{font:inherit;padding:.5rem 1.25rem;'
            'margin-right:.5rem}code{color:#f0b35a}</style></head><body>'
            '<h1>${_escape(title)}</h1>$body</body></html>',
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'cache-control': 'no-store',
          'x-frame-options': 'DENY',
          'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'",
        },
      );

  static Response _json(
    Object body, [
    int status = 200,
    Map<String, String> headers = const {},
  ]) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8', ...headers},
  );
}
