import 'dart:convert';
import 'dart:io';

import 'package:anki_core/anki_core.dart';
import 'package:anki_server/api.dart';
import 'package:anki_server/config.dart';
import 'package:anki_server/mcp/client_metadata.dart';
import 'package:anki_server/mcp/token_signer.dart';
import 'package:anki_server/memory_sync_store.dart';
import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const _publicUrl = 'https://anki.example.com';
const _secret = 'test-secret-test-secret-test-secret';
const _user = 'me@x.io';

void main() {
  final config = Config.fromEnv(const {
    'MCP_SECRET': _secret,
    'PUBLIC_URL': _publicUrl,
  });
  late MemorySyncStore store;
  late Handler handler;
  late Map<String, MetadataDocument> publishedDocuments;
  late List<Uri> fetchedDocuments;

  setUp(() {
    store = MemorySyncStore();
    publishedDocuments = {};
    fetchedDocuments = [];
    handler = buildHandler(
      store,
      config,
      clientDocuments: ClientMetadataDocuments(
        fetch: (url) async {
          fetchedDocuments.add(url);
          return publishedDocuments[url.toString()] ??
              (status: 404, contentType: 'text/html', body: '', maxAge: null);
        },
      ),
    );
  });

  Future<Map<String, dynamic>> json(Response r) async =>
      jsonDecode(await r.readAsString()) as Map<String, dynamic>;

  Future<String> personalToken() async {
    final r = await handler(
      Request(
        'GET',
        Uri.parse('$_publicUrl/api/mcp/token'),
        headers: {'Remote-Email': _user},
      ),
    );
    expect(r.statusCode, 200);
    return (await json(r))['token'] as String;
  }

  Future<Response> rpc(String? token, Map<String, Object?> message) async =>
      handler(
        Request(
          'POST',
          Uri.parse('$_publicUrl/mcp'),
          headers: {
            'authorization': ?(token == null ? null : 'Bearer $token'),
            'content-type': 'application/json',
          },
          body: jsonEncode({'jsonrpc': '2.0', ...message}),
        ),
      );

  Future<Map<String, dynamic>> callTool(
    String token,
    String name, [
    Map<String, Object?> arguments = const {},
  ]) async {
    final r = await rpc(token, {
      'id': 1,
      'method': 'tools/call',
      'params': {'name': name, 'arguments': arguments},
    });
    expect(r.statusCode, 200);
    return (await json(r))['result'] as Map<String, dynamic>;
  }

  group('mcp endpoint', () {
    test('rejects missing and forged tokens with resource metadata', () async {
      for (final token in [null, 'nope', '$_secret.x']) {
        final r = await rpc(token, {'id': 1, 'method': 'ping'});
        expect(r.statusCode, 401);
        expect(
          r.headers['www-authenticate'],
          contains('$_publicUrl/.well-known/oauth-protected-resource'),
        );
      }
    });

    test(
      'answers GET with 405 instead of falling through to web assets',
      () async {
        final webRoot = Directory.systemTemp.createTempSync('web');
        addTearDown(() => webRoot.deleteSync(recursive: true));
        File('${webRoot.path}/index.html').writeAsStringSync('<html></html>');
        final withWeb = buildHandler(
          store,
          Config.fromEnv({
            'MCP_SECRET': _secret,
            'PUBLIC_URL': _publicUrl,
            'WEB_ROOT': webRoot.path,
          }),
        );
        final r = await withWeb(Request('GET', Uri.parse('$_publicUrl/mcp')));
        expect(r.statusCode, 405);
        expect(r.headers['allow'], 'POST');
      },
    );

    test('ignores the proxy identity header', () async {
      final r = await handler(
        Request(
          'POST',
          Uri.parse('$_publicUrl/mcp'),
          headers: {'Remote-Email': _user},
          body: '{}',
        ),
      );
      expect(r.statusCode, 401);
    });

    test('initialize negotiates the protocol version', () async {
      final token = await personalToken();
      final known = await json(
        await rpc(token, {
          'id': 1,
          'method': 'initialize',
          'params': {'protocolVersion': '2025-06-18'},
        }),
      );
      expect(known['result']['protocolVersion'], '2025-06-18');
      expect(known['result']['capabilities'], contains('tools'));
      final unknown = await json(
        await rpc(token, {
          'id': 2,
          'method': 'initialize',
          'params': {'protocolVersion': '1999-01-01'},
        }),
      );
      expect(unknown['result']['protocolVersion'], '2025-11-25');
    });

    test('notifications are accepted without a body', () async {
      final r = await rpc(await personalToken(), {
        'method': 'notifications/initialized',
      });
      expect(r.statusCode, 202);
    });

    test('tools/list exposes every tool with a schema', () async {
      final body = await json(
        await rpc(await personalToken(), {'id': 1, 'method': 'tools/list'}),
      );
      final tools = (body['result']['tools'] as List)
          .cast<Map<String, dynamic>>();
      expect(tools.map((t) => t['name']), [
        'list_decks',
        'list_cards',
        'get_card',
        'get_study_overview',
        'create_deck',
        'rename_deck',
        'add_cards',
        'edit_card',
        'remove_card',
        'delete_deck',
      ]);
      for (final tool in tools) {
        expect(tool['inputSchema']['type'], 'object');
      }
    });

    test('unknown method is a JSON-RPC error', () async {
      final body = await json(
        await rpc(await personalToken(), {'id': 7, 'method': 'nope'}),
      );
      expect(body['id'], 7);
      expect(body['error']['code'], -32601);
    });
  });

  group('flashcard tools', () {
    test('create, add, list, edit, remove round trip', () async {
      final token = await personalToken();
      final deck = (await callTool(token, 'create_deck', {
        'name': 'Rust',
      }))['structuredContent'];
      expect(deck['existing'], false);
      final again = (await callTool(token, 'create_deck', {
        'name': 'rust',
      }))['structuredContent'];
      expect(again['id'], deck['id']);
      expect(again['existing'], true);

      final added = (await callTool(token, 'add_cards', {
        'deck_id': deck['id'],
        'cards': [
          {'front': 'What is `Box`?', 'back': 'A heap pointer.'},
          {'front': 'What is `Rc`?', 'back': 'Shared ownership.'},
          {'front': ' what is `box`? ', 'back': 'dup'},
        ],
      }))['structuredContent'];
      expect(added['added'], hasLength(2));
      expect(added['skipped'], hasLength(1));

      final decks = (await callTool(token, 'list_decks'))['structuredContent'];
      expect(decks['decks'], [
        allOf(
          containsPair('name', 'Rust'),
          containsPair('card_count', 2),
          containsPair('due_count', 2),
        ),
      ]);

      final search = (await callTool(token, 'list_cards', {
        'query': 'shared',
      }))['structuredContent'];
      expect(search['total'], 1);
      final cardId = search['cards'][0]['id'] as String;
      expect(search['cards'][0]['deck_name'], 'Rust');
      expect(search['cards'][0]['state'], 'new');

      await callTool(token, 'edit_card', {'card_id': cardId, 'back': 'Rc<T>'});
      final card = (await callTool(token, 'get_card', {
        'card_id': cardId,
      }))['structuredContent'];
      expect(card['front'], 'What is `Rc`?');
      expect(card['back'], 'Rc<T>');
      expect(card['reviews'], isEmpty);

      await callTool(token, 'remove_card', {'card_id': cardId});
      final snapshot = await store.collection(_user);
      expect(snapshot.collection.card(cardId), isNull);
      expect(snapshot.collection.decks.single.cards, hasLength(1));
    });

    test('writes are ordinary sync ops other replicas pull', () async {
      final token = await personalToken();
      await callTool(token, 'create_deck', {'name': 'Go'});
      final pull = await store.sync(_user, const SyncPush(clientId: 'phone'));
      expect(pull.ops.single.op, isA<DeckCreated>());
    });

    test('invalid arguments come back as tool errors', () async {
      final token = await personalToken();
      final missing = await callTool(token, 'add_cards', {
        'deck_id': 'missing',
        'cards': [
          {'front': 'a', 'back': 'b'},
        ],
      });
      expect(missing['isError'], true);
      expect(missing['content'][0]['text'], contains('no deck'));

      final deck = (await callTool(token, 'create_deck', {
        'name': 'D',
      }))['structuredContent'];
      final empty = await callTool(token, 'add_cards', {
        'deck_id': deck['id'],
        'cards': [
          {'front': '  ', 'back': 'b'},
        ],
      });
      expect(empty['isError'], true);
      expect((await store.collection(_user)).collection.decks.single.cards, []);
    });

    test('delete_deck removes its cards', () async {
      final token = await personalToken();
      final deck = (await callTool(token, 'create_deck', {
        'name': 'Tmp',
      }))['structuredContent'];
      await callTool(token, 'add_cards', {
        'deck_id': deck['id'],
        'cards': [
          {'front': 'q', 'back': 'a'},
        ],
      });
      final deleted = (await callTool(token, 'delete_deck', {
        'deck_id': deck['id'],
      }))['structuredContent'];
      expect(deleted['removed_cards'], 1);
      expect(
        (await callTool(token, 'list_decks'))['structuredContent']['decks'],
        isEmpty,
      );
    });

    test('users are isolated', () async {
      final token = await personalToken();
      await callTool(token, 'create_deck', {'name': 'Mine'});
      final other = TokenSigner(_secret)
          .sign('access', {'sub': 'other@x.io', 'aud': '$_publicUrl/mcp'});
      expect(
        (await callTool(other, 'list_decks'))['structuredContent']['decks'],
        isEmpty,
      );
    });
  });

  group('oauth', () {
    const redirectUri = 'https://client.example/callback';
    const verifier = 'a-long-enough-code-verifier-for-pkce-tests-0123456789';
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');

    Future<String> register({String name = 'Test <b>client</b>'}) async {
      final r = await handler(
        Request(
          'POST',
          Uri.parse('$_publicUrl/oauth/register'),
          body: jsonEncode({
            'client_name': name,
            'redirect_uris': [redirectUri],
          }),
        ),
      );
      expect(r.statusCode, 201);
      return (await json(r))['client_id'] as String;
    }

    Future<Response> authorize(String clientId, {String? user = _user}) async =>
        handler(
          Request(
            'GET',
            Uri.parse('$_publicUrl/oauth/authorize').replace(
              queryParameters: {
                'response_type': 'code',
                'client_id': clientId,
                'redirect_uri': redirectUri,
                'code_challenge': challenge,
                'code_challenge_method': 'S256',
                'state': 'xyz',
                'resource': '$_publicUrl/mcp',
              },
            ),
            headers: {'Remote-Email': ?user},
          ),
        );

    Future<Response> decide(String consent, String decision) async => handler(
      Request(
        'POST',
        Uri.parse('$_publicUrl/oauth/authorize'),
        headers: {
          'Remote-Email': _user,
          'content-type': 'application/x-www-form-urlencoded',
        },
        body: Uri(queryParameters: {'consent': consent, 'decision': decision})
            .query,
      ),
    );

    Future<Response> token(Map<String, String> form) async => handler(
      Request(
        'POST',
        Uri.parse('$_publicUrl/oauth/token'),
        headers: {'content-type': 'application/x-www-form-urlencoded'},
        body: Uri(queryParameters: form).query,
      ),
    );

    String consentOf(String page) =>
        RegExp(r'name="consent" value="([^"]+)"').firstMatch(page)!.group(1)!;

    test('metadata points clients at the endpoints', () async {
      final resource = await json(
        await handler(
          Request(
            'GET',
            Uri.parse('$_publicUrl/.well-known/oauth-protected-resource'),
          ),
        ),
      );
      expect(resource['resource'], '$_publicUrl/mcp');
      expect(resource['authorization_servers'], [_publicUrl]);
      final server = await json(
        await handler(
          Request(
            'GET',
            Uri.parse('$_publicUrl/.well-known/oauth-authorization-server'),
          ),
        ),
      );
      expect(server['token_endpoint'], '$_publicUrl/oauth/token');
      expect(server['code_challenge_methods_supported'], ['S256']);
      expect(server['client_id_metadata_document_supported'], isTrue);
    });

    group('client id metadata documents', () {
      const documentClientId = 'https://client.example/oauth/client.json';

      void publish(
        Map<String, Object?> metadata, {
        String url = documentClientId,
        int status = 200,
        String contentType = 'application/json',
      }) => publishedDocuments[url] = (
        status: status,
        contentType: contentType,
        body: jsonEncode(metadata),
        maxAge: null,
      );

      Map<String, Object?> metadata({
        String clientId = documentClientId,
        List<String> redirectUris = const [redirectUri],
      }) => {
        'client_id': clientId,
        'client_name': 'Document <i>client</i>',
        'redirect_uris': redirectUris,
        'grant_types': ['authorization_code', 'refresh_token'],
        'token_endpoint_auth_method': 'none',
      };

      test('authorizes a URL client id and issues tokens for it', () async {
        publish(metadata());
        final page = await authorize(documentClientId);
        expect(page.statusCode, 200);
        final html = await page.readAsString();
        expect(html, contains('<title>Connect Document &lt;i&gt;client'));
        expect(html, contains('published by <code>client.example</code>'));

        final approved = await decide(consentOf(html), 'allow');
        final code = Uri.parse(approved.headers['location']!)
            .queryParameters['code']!;
        final exchange = {
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': redirectUri,
          'code_verifier': verifier,
        };
        expect(
          (await token({...exchange, 'client_id': await register()}))
              .statusCode,
          400,
        );
        final issued = await json(
          await token({...exchange, 'client_id': documentClientId}),
        );
        expect(issued['access_token'], isA<String>());
      });

      test('loopback redirects match on any port', () async {
        publish(metadata(redirectUris: ['http://localhost/callback']));
        Future<Response> authorizeAt(String redirect) async => handler(
          Request(
            'GET',
            Uri.parse('$_publicUrl/oauth/authorize').replace(
              queryParameters: {
                'response_type': 'code',
                'client_id': documentClientId,
                'redirect_uri': redirect,
                'code_challenge': challenge,
                'code_challenge_method': 'S256',
              },
            ),
            headers: {'Remote-Email': _user},
          ),
        );
        expect(
          (await authorizeAt('http://localhost:53682/callback')).statusCode,
          200,
        );
        expect(
          (await authorizeAt('http://localhost:53682/other')).statusCode,
          400,
        );
        expect(
          (await authorizeAt('http://127.0.0.1:53682/callback')).statusCode,
          400,
        );
      });

      test('accepts the published Claude and ChatGPT documents', () async {
        const claude = 'https://claude.ai/oauth/mcp-oauth-client-metadata';
        publish({
          'client_id': claude,
          'client_name': 'Claude',
          'client_uri': 'https://claude.ai',
          'redirect_uris': [redirectUri],
          'grant_types': [
            'authorization_code',
            'refresh_token',
            'urn:ietf:params:oauth:grant-type:jwt-bearer',
          ],
          'response_types': ['code'],
          'token_endpoint_auth_method': 'none',
        }, url: claude);
        expect((await authorize(claude)).statusCode, 200);

        const chatGpt = 'https://chatgpt.com/oauth/client.json';
        Map<String, Object?> chatGptDocument(List<String> methods) => {
          'client_id': chatGpt,
          'client_name': 'ChatGPT',
          'redirect_uris': [redirectUri],
          'grant_types': ['authorization_code', 'refresh_token'],
          'response_types': ['code'],
          'token_endpoint_auth_method': 'private_key_jwt',
          'token_endpoint_auth_methods_supported': methods,
          'token_endpoint_auth_signing_alg': 'RS256',
          'jwks_uri': 'https://chatgpt.com/oauth/jwks.json',
        };
        publish(chatGptDocument(['none', 'private_key_jwt']), url: chatGpt);
        final page = await authorize(chatGpt);
        expect(page.statusCode, 200);
        final approved = await decide(
          consentOf(await page.readAsString()),
          'allow',
        );
        final issued = await json(
          await token({
            'grant_type': 'authorization_code',
            'code': Uri.parse(approved.headers['location']!)
                .queryParameters['code']!,
            'client_id': chatGpt,
            'redirect_uri': redirectUri,
            'code_verifier': verifier,
          }),
        );
        expect(issued['access_token'], isA<String>());

        const signedOnly = 'https://chatgpt.com/oauth/signed/client.json';
        publish({
          ...chatGptDocument(['private_key_jwt']),
          'client_id': signedOnly,
        }, url: signedOnly);
        expect((await authorize(signedOnly)).statusCode, 400);
      });

      test('caches the document between authorizations', () async {
        publish(metadata());
        expect((await authorize(documentClientId)).statusCode, 200);
        expect((await authorize(documentClientId)).statusCode, 200);
        expect(fetchedDocuments, hasLength(1));
      });

      test('rejects documents that do not vouch for the request', () async {
        Future<String> rejection() async {
          final r = await authorize(documentClientId);
          expect(r.statusCode, 400);
          expect(r.headers['location'], isNull);
          return r.readAsString();
        }

        expect(await rejection(), contains('HTTP 404'));
        publish(metadata(clientId: 'https://other.example/client.json'));
        expect(await rejection(), contains('does not match'));
      });

      test('rejects unlisted redirects, secrets and non-JSON', () async {
        for (final (index, document) in [
          metadata(redirectUris: ['https://elsewhere.example/cb']),
          {...metadata(), 'token_endpoint_auth_method': 'client_secret_basic'},
          {...metadata(), 'client_secret': 's'},
        ].indexed) {
          final clientId = 'https://client.example/c$index.json';
          publish({...document, 'client_id': clientId}, url: clientId);
          expect((await authorize(clientId)).statusCode, 400);
        }
        publish(metadata(), contentType: 'text/html');
        expect((await authorize(documentClientId)).statusCode, 400);
      });

      test(
        'rejects client id URLs without a path or with a fragment',
        () async {
          for (final clientId in [
            'https://client.example',
            'https://client.example/',
            'https://client.example/c.json#x',
            'https://user@client.example/c.json',
            'https://client.example/a/../c.json',
          ]) {
            expect(
              (await authorize(clientId)).statusCode,
              400,
              reason: clientId,
            );
          }
          expect(fetchedDocuments, isEmpty);
        },
      );

      test('only public addresses are fetched', () async {
        for (final address in [
          '10.77.77.1',
          '127.0.0.1',
          '172.20.0.5',
          '192.168.1.1',
          '169.254.169.254',
          '100.64.0.1',
          '0.0.0.0',
          '::1',
          '::',
          'fd00::1',
          'fe80::1',
          '::ffff:10.0.0.1',
        ]) {
          expect(
            ClientMetadataDocuments.isPublicAddress(InternetAddress(address)),
            isFalse,
            reason: address,
          );
        }
        for (final address in ['8.8.8.8', '2606:4700::1111']) {
          expect(
            ClientMetadataDocuments.isPublicAddress(InternetAddress(address)),
            isTrue,
            reason: address,
          );
        }
        await expectLater(
          ClientMetadataDocuments.fetchPublic(
            Uri.parse('https://localhost/client.json'),
          ),
          throwsA(isA<ClientMetadataException>()),
        );
      });
    });

    test('registration rejects non-https redirects', () async {
      final r = await handler(
        Request(
          'POST',
          Uri.parse('$_publicUrl/oauth/register'),
          body: jsonEncode({
            'redirect_uris': ['http://evil.example/cb'],
          }),
        ),
      );
      expect(r.statusCode, 400);
    });

    test('authorize requires the proxy identity', () async {
      final r = await authorize(await register(), user: null);
      expect(r.statusCode, 401);
    });

    test('full authorization code flow with PKCE and refresh', () async {
      final clientId = await register();
      final page = await authorize(clientId);
      expect(page.statusCode, 200);
      final html = await page.readAsString();
      expect(html, contains('<title>Connect Test &lt;b&gt;client'));

      final approved = await decide(consentOf(html), 'allow');
      expect(approved.statusCode, 302);
      final location = Uri.parse(approved.headers['location']!);
      expect(location.toString(), startsWith(redirectUri));
      expect(location.queryParameters['state'], 'xyz');
      final code = location.queryParameters['code']!;

      final wrongVerifier = await token({
        'grant_type': 'authorization_code',
        'code': code,
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'code_verifier': '${verifier}x',
      });
      expect(wrongVerifier.statusCode, 400);

      final exchange = {
        'grant_type': 'authorization_code',
        'code': code,
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'code_verifier': verifier,
      };
      final issued = await json(await token(exchange));
      expect(issued['token_type'], 'Bearer');
      final pong = await rpc(issued['access_token'] as String, {
        'id': 1,
        'method': 'ping',
      });
      expect(pong.statusCode, 200);

      expect((await token(exchange)).statusCode, 400);

      final refreshed = await json(
        await token({
          'grant_type': 'refresh_token',
          'refresh_token': issued['refresh_token'] as String,
          'client_id': clientId,
        }),
      );
      expect(refreshed['access_token'], isA<String>());
      final otherClient = await token({
        'grant_type': 'refresh_token',
        'refresh_token': issued['refresh_token'] as String,
        'client_id': await register(name: 'Other'),
      });
      expect(otherClient.statusCode, 400);
    });

    test('deny redirects with access_denied', () async {
      final html = await (await authorize(await register())).readAsString();
      final denied = await decide(consentOf(html), 'deny');
      expect(
        Uri.parse(denied.headers['location']!).queryParameters['error'],
        'access_denied',
      );
    });

    test('consent from another user is rejected', () async {
      final html = await (await authorize(await register())).readAsString();
      final r = await handler(
        Request(
          'POST',
          Uri.parse('$_publicUrl/oauth/authorize'),
          headers: {
            'Remote-Email': 'attacker@x.io',
            'content-type': 'application/x-www-form-urlencoded',
          },
          body: Uri(
            queryParameters: {'consent': consentOf(html), 'decision': 'allow'},
          ).query,
        ),
      );
      expect(r.statusCode, 400);
    });

    test('codes cannot be used as access tokens', () async {
      final html = await (await authorize(await register())).readAsString();
      final approved = await decide(consentOf(html), 'allow');
      final code = Uri.parse(approved.headers['location']!)
          .queryParameters['code']!;
      expect((await rpc(code, {'id': 1, 'method': 'ping'})).statusCode, 401);
    });
  });

  group('token signer', () {
    final signer = TokenSigner(_secret);

    test('rejects other types, tampering and expiry', () {
      final now = DateTime.utc(2026, 1, 1);
      final token = signer.sign(
        'access',
        {'sub': 'a'},
        ttl: const Duration(minutes: 1),
        now: now,
      );
      expect(signer.verify(token, 'access', now: now)?['sub'], 'a');
      expect(signer.verify(token, 'refresh', now: now), isNull);
      expect(
        signer.verify(
          token,
          'access',
          now: now.add(const Duration(minutes: 2)),
        ),
        isNull,
      );
      final forged = TokenSigner('${_secret}x').sign('access', {'sub': 'a'});
      expect(signer.verify(forged, 'access'), isNull);
    });
  });

  group('config', () {
    test('MCP needs a long secret and an https public URL', () {
      expect(
        () => Config.fromEnv(const {'MCP_SECRET': 'short', 'PUBLIC_URL': 'x'}),
        throwsArgumentError,
      );
      expect(
        () => Config.fromEnv(const {'MCP_SECRET': _secret}),
        throwsArgumentError,
      );
      expect(
        () => Config.fromEnv(const {
          'MCP_SECRET': _secret,
          'PUBLIC_URL': 'http://anki.example.com',
        }),
        throwsArgumentError,
      );
      expect(
        Config.fromEnv(const {
          'MCP_SECRET': _secret,
          'PUBLIC_URL': 'http://localhost:8080',
        }).publicUrl,
        Uri.parse('http://localhost:8080'),
      );
    });

    test('mcp routes are absent without a secret', () async {
      final plain = buildHandler(store, Config.fromEnv(const {}));
      final r = await plain(
        Request('POST', Uri.parse('http://localhost/mcp'), body: '{}'),
      );
      expect(r.statusCode, 404);
    });
  });
}
