import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';

import 'flashcard_tools.dart';
import 'oauth_server.dart';

final _log = Logger('mcp');

/// - **Transport**: Streamable HTTP, answering every POST with a single JSON
///   response; no SSE stream, no sessions, so any instance can serve any call.
/// - **Auth**: bearer tokens only. The identity header is ignored here because
///   proxies that let `/mcp` bypass login do not necessarily strip it.
class McpEndpoint {
  McpEndpoint(this._tools, this._oauth, {required this.maxBodyBytes});

  static const supportedProtocolVersions = [
    '2025-11-25',
    '2025-06-18',
    '2025-03-26',
  ];
  static const _instructions =
      'Flashcards of a spaced-repetition app. Call list_decks first to get '
      'deck ids. Card faces are Markdown. Prefer one add_cards call with many '
      'cards over many calls. remove_card and delete_deck cannot be undone: '
      'confirm with the user before calling them.';

  final FlashcardTools _tools;
  final OAuthServer _oauth;
  final int maxBodyBytes;

  Future<Response> call(Request request) async {
    if (request.method == 'OPTIONS') return Response(204);
    if (request.method != 'POST') {
      return Response(405, headers: {'allow': 'POST'});
    }
    final user = _authenticate(request);
    if (user == null) {
      return Response(
        401,
        body: jsonEncode({'error': 'invalid_token'}),
        headers: {
          'content-type': 'application/json',
          'www-authenticate':
              'Bearer resource_metadata="${_oauth.resourceMetadataUrl}"',
        },
      );
    }
    final Object? message;
    try {
      message = jsonDecode(await _readBody(request));
    } on FormatException {
      return _reply(_error(null, -32700, 'parse error'));
    } on _BodyTooLarge {
      return _reply(_error(null, -32600, 'request body too large'), 413);
    }
    if (message is! Map<String, dynamic> || message['jsonrpc'] != '2.0') {
      return _reply(_error(null, -32600, 'expected one JSON-RPC 2.0 message'));
    }
    final id = message['id'];
    if (id == null) return Response(202);
    final method = message['method'];
    if (method is! String) {
      return _reply(_error(id, -32600, 'missing method'));
    }
    final params = message['params'];
    return _reply(
      await _dispatch(
        user,
        id,
        method,
        params is Map<String, dynamic> ? params : const {},
      ),
    );
  }

  String? _authenticate(Request request) {
    final authorization = request.headers['authorization'];
    if (authorization == null ||
        !authorization.toLowerCase().startsWith('bearer ')) {
      return null;
    }
    return _oauth.userOf(authorization.substring(7).trim());
  }

  Future<Map<String, Object?>> _dispatch(
    String user,
    Object id,
    String method,
    Map<String, dynamic> params,
  ) async {
    switch (method) {
      case 'initialize':
        final requested = params['protocolVersion'];
        return _result(id, {
          'protocolVersion': supportedProtocolVersions.contains(requested)
              ? requested
              : supportedProtocolVersions.first,
          'capabilities': {
            'tools': {'listChanged': false},
          },
          'serverInfo': {
            'name': 'poormans-anki',
            'title': 'Poormans Anki',
            'version': '1.0.0',
          },
          'instructions': _instructions,
        });
      case 'ping':
        return _result(id, {});
      case 'tools/list':
        return _result(id, {'tools': _tools.definitions});
      case 'tools/call':
        final name = params['name'];
        final arguments = params['arguments'] ?? const <String, dynamic>{};
        if (name is! String || arguments is! Map<String, dynamic>) {
          return _error(id, -32602, 'expected name and an arguments object');
        }
        try {
          final output = await _tools.call(user, name, arguments);
          return _result(id, {
            'content': [
              {'type': 'text', 'text': jsonEncode(output)},
            ],
            'structuredContent': output,
            'isError': false,
          });
        } on ToolFailure catch (e) {
          return _result(id, {
            'content': [
              {'type': 'text', 'text': e.message},
            ],
            'isError': true,
          });
        } on Object catch (e, st) {
          _log.severe('tool $name failed', e, st);
          return _error(id, -32603, 'internal error');
        }
      default:
        return _error(id, -32601, 'method not found: $method');
    }
  }

  Future<String> _readBody(Request request) async {
    final declared = request.contentLength;
    if (declared != null && declared > maxBodyBytes) throw _BodyTooLarge();
    final bytes = <int>[];
    await for (final chunk in request.read()) {
      bytes.addAll(chunk);
      if (bytes.length > maxBodyBytes) throw _BodyTooLarge();
    }
    return utf8.decode(bytes);
  }

  static Map<String, Object?> _result(Object id, Map<String, Object?> result) =>
      {'jsonrpc': '2.0', 'id': id, 'result': result};

  static Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  static Response _reply(Map<String, Object?> message, [int status = 200]) =>
      Response(
        status,
        body: jsonEncode(message),
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
}

class _BodyTooLarge implements Exception {}
