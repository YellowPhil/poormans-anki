import 'dart:convert';

import 'package:anki_core/anki_core.dart';
import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';

import 'config.dart';
import 'mcp/client_metadata.dart';
import 'mcp/flashcard_tools.dart';
import 'mcp/mcp_endpoint.dart';
import 'mcp/oauth_server.dart';
import 'mcp/token_signer.dart';
import 'sync_store.dart';

final _log = Logger('api');
final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// `/healthz` is public; `/api/*` requires the identity header, which must be
/// set by a trusted proxy that strips any client-supplied value.
Handler buildHandler(
  SyncStore store,
  Config config, {
  ClientMetadataDocuments? clientDocuments,
}) {
  final api = Router()
    ..get(
      '/v1/me',
      (Request r) => _json({'email': _user(r), 'logoutUrl': ?config.logoutUrl}),
    )
    ..all(
      '/v1/sync',
      (Request r) =>
          _json({'error': 'sync protocol v1 was retired; update the app'}, 410),
    )
    ..post('/v2/sync', (Request r) async {
      final push = SyncPush.fromJson(await _readJson(r, config.maxBodyBytes));
      try {
        return _json((await store.sync(_user(r), push)).toJson());
      } on CursorExpired catch (e) {
        return _json({'error': 'cursor expired', 'floor': e.floor}, 410);
      }
    })
    ..get(
      '/v2/collection',
      (Request r) async => _json((await store.collection(_user(r))).toJson()),
    );
  final requireUser = _requireUser(config.userHeader);

  final root = Router()
    ..get('/healthz', (Request r) async {
      final ok = await store.healthy();
      return _json({
        'status': ok ? 'ok' : 'degraded',
        'database': ok,
      }, ok ? 200 : 503);
    })
    ..mount('/api/', requireUser(api.call));

  final mcpSecret = config.mcpSecret;
  if (mcpSecret != null) {
    final oauth = OAuthServer(
      signer: TokenSigner(mcpSecret),
      publicUrl: config.publicUrl!,
      clientDocuments: clientDocuments,
    );
    final mcp = McpEndpoint(
      FlashcardTools(store),
      oauth,
      maxBodyBytes: config.maxBodyBytes,
    );
    oauth.addPublicRoutes(root);
    root
      ..all('/mcp', mcp.call)
      ..get('/oauth/authorize', requireUser(oauth.authorize))
      ..post('/oauth/authorize', requireUser(oauth.authorize));
    api.get(
      '/mcp/token',
      (Request r) => _json(
        {
          'token': oauth.mintPersonalToken(_user(r)),
          'token_type': 'Bearer',
          'expires_in': OAuthServer.personalTokenTtl.inSeconds,
          'mcp_url': oauth.resource,
        },
        200,
        {'cache-control': 'no-store'},
      ),
    );
  }

  Handler handler = root.call;
  final webRoot = config.webRoot;
  if (webRoot != null) {
    final static = createStaticHandler(webRoot, defaultDocument: 'index.html');
    final index = createStaticHandler(webRoot, defaultDocument: 'index.html');
    handler = Cascade(statusCodes: const [404])
        .add(root.call)
        .add(_revalidate(static))
        .add(_revalidate((r) => index(r.change(path: r.url.path))))
        .handler;
  }
  return const Pipeline()
      .addMiddleware(_logging())
      .addMiddleware(_errors())
      .addMiddleware(_cors(config.corsOrigin))
      .addMiddleware(_bearerCors())
      .addHandler(handler);
}

String _user(Request r) => r.context['user'] as String;

Middleware _requireUser(String header) =>
    (inner) => (request) {
      final raw = request.headers[header]?.trim().toLowerCase();
      if (raw == null || raw.isEmpty) {
        return _json({'error': 'missing $header header'}, 401);
      }
      if (!_email.hasMatch(raw)) {
        return _json({'error': 'invalid $header header'}, 401);
      }
      return inner(request.change(context: {'user': raw}));
    };

Middleware _errors() =>
    (inner) => (request) async {
      try {
        return await inner(request);
      } on _BadRequest catch (e) {
        return _json({'error': e.message}, e.status);
      } on FormatException catch (e) {
        return _json({'error': 'malformed request: ${e.message}'}, 400);
      } on TypeError catch (e) {
        return _json({'error': 'malformed request: $e'}, 400);
      } on Object catch (e, st) {
        _log.severe('unhandled', e, st);
        return _json({'error': 'internal error'}, 500);
      }
    };

/// Flutter web assets have unhashed names, so caches (browser, Cloudflare)
/// must revalidate them or they keep serving the previous build.
Handler _revalidate(Handler inner) => (request) async {
  final response = await inner(request);
  return response.statusCode == 404
      ? response
      : response.change(headers: {'cache-control': 'no-cache'});
};

Middleware _logging() =>
    (inner) => (request) async {
      final started = DateTime.now();
      final response = await inner(request);
      final ms = DateTime.now().difference(started).inMilliseconds;
      _log.info(
        '${request.method} /${request.url.path} ${response.statusCode} ${ms}ms',
      );
      return response;
    };

bool _isBearerPath(Request r) =>
    r.url.path == 'mcp' || OAuthServer.publicPaths.contains(r.url.path);

/// Any origin may call the bearer-token routes: they never read cookies or
/// the identity header, so browser-based MCP clients carry no ambient
/// authority.
Middleware _bearerCors() {
  const headers = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers':
        'Authorization, Content-Type, Mcp-Protocol-Version, Mcp-Session-Id',
    'Access-Control-Expose-Headers': 'WWW-Authenticate, Mcp-Session-Id',
  };
  return (inner) => (request) async {
    if (!_isBearerPath(request)) return inner(request);
    if (request.method == 'OPTIONS') return Response(204, headers: headers);
    return (await inner(request)).change(headers: headers);
  };
}

Middleware _cors(String? origin) {
  if (origin == null) return (inner) => inner;
  final headers = {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Remote-Email',
    'Vary': 'Origin',
  };
  return (inner) => (request) async {
    if (_isBearerPath(request)) return inner(request);
    if (request.method == 'OPTIONS') return Response(204, headers: headers);
    final response = await inner(request);
    return response.change(headers: headers);
  };
}

class _BadRequest implements Exception {
  const _BadRequest(this.message, [this.status = 400]);

  final String message;
  final int status;
}

Future<Map<String, dynamic>> _readJson(Request r, int maxBytes) async {
  final declared = r.contentLength;
  if (declared != null && declared > maxBytes) {
    throw const _BadRequest('request body too large', 413);
  }
  final bytes = <int>[];
  await for (final chunk in r.read()) {
    bytes.addAll(chunk);
    if (bytes.length > maxBytes) {
      throw const _BadRequest('request body too large', 413);
    }
  }
  final decoded = jsonDecode(utf8.decode(bytes));
  if (decoded is! Map<String, dynamic>) {
    throw const _BadRequest('request body must be a JSON object');
  }
  return decoded;
}

Response _json(
  Object body, [
  int status = 200,
  Map<String, String> headers = const {},
]) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);
