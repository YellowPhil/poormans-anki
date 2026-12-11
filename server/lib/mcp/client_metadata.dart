import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A client the authorization server trusts with [redirectUris]: either a
/// signed RFC 7591 registration or a fetched Client ID Metadata Document.
class OAuthClient {
  const OAuthClient({
    required this.name,
    required this.redirectUris,
    this.documentHost,
  });

  final String name;
  final List<String> redirectUris;

  /// Host serving the metadata document; null for registered clients. The
  /// only part of a document client that its author cannot choose freely.
  final String? documentHost;
}

class ClientMetadataException implements Exception {
  const ClientMetadataException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef MetadataDocument = ({
  int status,
  String? contentType,
  String body,
  Duration? maxAge,
});

/// - **Spec**: draft-ietf-oauth-client-id-metadata-document, as adopted by
///   MCP 2025-11-25: an https `client_id` names a JSON document whose
///   `client_id` is that same URL.
/// - **SSRF**: [fetchPublic] connects only to the vetted public address it
///   resolved, never follows redirects and caps size and time.
/// - **Cache**: in-process, honouring `max-age` within [minCache]–[maxCache].
class ClientMetadataDocuments {
  ClientMetadataDocuments({
    Future<MetadataDocument> Function(Uri url)? fetch,
    DateTime Function()? clock,
  }) : _fetch = fetch ?? fetchPublic,
       _clock = clock ?? DateTime.now;

  static const maxBytes = 5 * 1024;
  static const timeout = Duration(seconds: 5);
  static const minCache = Duration(minutes: 1);
  static const defaultCache = Duration(minutes: 5);
  static const maxCache = Duration(hours: 1);
  static const _maxEntries = 256;

  final Future<MetadataDocument> Function(Uri url) _fetch;
  final DateTime Function() _clock;
  final _cache = <String, ({DateTime expiresAt, OAuthClient client})>{};

  static bool isDocumentClientId(String clientId) =>
      clientId.startsWith('https://');

  /// Throws [ClientMetadataException] when the URL or document is invalid.
  Future<OAuthClient> resolve(String clientId) async {
    final cached = _cache[clientId];
    if (cached != null && _clock().isBefore(cached.expiresAt)) {
      return cached.client;
    }
    final url = _parseClientId(clientId);
    final MetadataDocument document;
    try {
      document = await _fetch(url).timeout(timeout);
    } on ClientMetadataException {
      rethrow;
    } on Object {
      throw const ClientMetadataException(
        'client metadata document could not be fetched',
      );
    }
    final client = _parse(clientId, url, document);
    final maxAge = document.maxAge ?? defaultCache;
    if (_cache.length >= _maxEntries) _cache.remove(_cache.keys.first);
    _cache[clientId] = (
      expiresAt: _clock().add(
        maxAge < minCache ? minCache : (maxAge > maxCache ? maxCache : maxAge),
      ),
      client: client,
    );
    return client;
  }

  static Uri _parseClientId(String clientId) {
    final url = Uri.tryParse(clientId);
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        url.path.length < 2 ||
        RegExp(r'/\.\.?(/|$|\?)').hasMatch(clientId) ||
        clientId.length > 2048) {
      throw const ClientMetadataException(
        'client_id must be an https URL with a path and no fragment',
      );
    }
    return url;
  }

  static OAuthClient _parse(
    String clientId,
    Uri url,
    MetadataDocument document,
  ) {
    if (document.status != 200) {
      throw ClientMetadataException(
        'client metadata document returned HTTP ${document.status}',
      );
    }
    if (!(document.contentType ?? '').startsWith('application/json')) {
      throw const ClientMetadataException(
        'client metadata document must be application/json',
      );
    }
    final Object? metadata;
    try {
      metadata = jsonDecode(document.body);
    } on FormatException {
      throw const ClientMetadataException('client metadata is not JSON');
    }
    if (metadata is! Map<String, dynamic>) {
      throw const ClientMetadataException('client metadata is not an object');
    }
    if (metadata['client_id'] != clientId) {
      throw const ClientMetadataException(
        'client metadata client_id does not match its URL',
      );
    }
    if (metadata.containsKey('client_secret') ||
        metadata.containsKey('client_secret_expires_at') ||
        !_acceptsPublicAuth(metadata)) {
      throw const ClientMetadataException(
        'only public clients (token_endpoint_auth_method none) are supported',
      );
    }
    final redirectUris = metadata['redirect_uris'];
    if (redirectUris is! List ||
        redirectUris.isEmpty ||
        redirectUris.length > 10 ||
        !redirectUris.every((u) => u is String && isAllowedRedirect(u))) {
      throw const ClientMetadataException(
        'redirect_uris must list https or loopback http URLs',
      );
    }
    final rawName = metadata['client_name'];
    return OAuthClient(
      name: rawName is String && rawName.trim().isNotEmpty
          ? _truncate(rawName.trim(), 100)
          : url.host,
      redirectUris: redirectUris.cast<String>(),
      documentHost: url.host,
    );
  }

  /// Clients such as ChatGPT prefer `private_key_jwt` in the singular field
  /// but list `none` in the plural one and pick from the intersection with
  /// the server's methods, which here is only `none`.
  static bool _acceptsPublicAuth(Map<String, dynamic> metadata) =>
      (metadata['token_endpoint_auth_method'] ?? 'none') == 'none' ||
      switch (metadata['token_endpoint_auth_methods_supported']) {
        final List<dynamic> methods => methods.contains('none'),
        _ => false,
      };

  static bool isAllowedRedirect(String uri) {
    final parsed = Uri.tryParse(uri);
    if (parsed == null || parsed.hasFragment || parsed.host.isEmpty) {
      return false;
    }
    return parsed.scheme == 'https' ||
        (parsed.scheme == 'http' &&
            const {
              'localhost',
              '127.0.0.1',
              '::1',
              '[::1]',
            }.contains(parsed.host));
  }

  /// Resolves [url]'s host and refuses any non-public address, then pins the
  /// connection to the vetted address so DNS cannot rebind in between.
  static Future<MetadataDocument> fetchPublic(Uri url) async {
    final addresses = await InternetAddress.lookup(url.host);
    final public = addresses.where(isPublicAddress).toList();
    if (public.isEmpty || public.length != addresses.length) {
      throw const ClientMetadataException(
        'client metadata host must resolve to public addresses only',
      );
    }
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = ((target, _, _) =>
          SecureSocket.startConnect(public.first, target.port));
    try {
      final request = await client.getUrl(url);
      request
        ..followRedirects = false
        ..headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) {
          throw const ClientMetadataException(
            'client metadata document is larger than 5 KiB',
          );
        }
      }
      return (
        status: response.statusCode,
        contentType: response.headers.contentType?.mimeType,
        body: utf8.decode(bytes, allowMalformed: true),
        maxAge: _maxAge(response.headers.value(HttpHeaders.cacheControlHeader)),
      );
    } finally {
      client.close(force: true);
    }
  }

  static Duration? _maxAge(String? cacheControl) {
    if (cacheControl == null) return null;
    if (cacheControl.contains('no-store') ||
        cacheControl.contains('no-cache')) {
      return Duration.zero;
    }
    final seconds = RegExp(r'max-age=(\d+)').firstMatch(cacheControl)?.group(1);
    return seconds == null ? null : Duration(seconds: int.parse(seconds));
  }

  static bool isPublicAddress(InternetAddress address) {
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) return _isPublicIPv4(b);
    if (address.type != InternetAddressType.IPv6) return false;
    final mappedIPv4 =
        b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    if (mappedIPv4) return _isPublicIPv4(b.sublist(12));
    if (b.every((x) => x == 0)) return false;
    if ((b[0] & 0xfe) == 0xfc) return false;
    if (b[0] == 0xfe && (b[1] & 0xc0) == 0xc0) return false;
    if (b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0d && b[3] == 0xb8) {
      return false;
    }
    if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b) {
      return false;
    }
    return true;
  }

  static bool _isPublicIPv4(List<int> b) =>
      !(b[0] == 0 ||
          b[0] == 10 ||
          b[0] == 127 ||
          b[0] >= 224 ||
          (b[0] == 100 && b[1] >= 64 && b[1] < 128) ||
          (b[0] == 169 && b[1] == 254) ||
          (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
          (b[0] == 192 && b[1] == 0 && b[2] == 0) ||
          (b[0] == 192 && b[1] == 0 && b[2] == 2) ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 198 && (b[1] == 18 || b[1] == 19)) ||
          (b[0] == 198 && b[1] == 51 && b[2] == 100) ||
          (b[0] == 203 && b[1] == 0 && b[2] == 113));

  static String _truncate(String text, int maxLength) =>
      text.length <= maxLength ? text : text.substring(0, maxLength);
}
