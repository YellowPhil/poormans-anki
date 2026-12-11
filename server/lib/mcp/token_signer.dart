import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Stateless HMAC-SHA256 tokens: rotating the secret is the only revocation.
/// The `typ` claim keeps a token minted for one purpose from passing as another.
class TokenSigner {
  TokenSigner(String secret) : _hmac = Hmac(sha256, utf8.encode(secret));

  final Hmac _hmac;

  String sign(
    String type,
    Map<String, Object?> claims, {
    Duration? ttl,
    DateTime? now,
  }) {
    final issuedAt = (now ?? DateTime.now()).toUtc();
    final payload = base64Url
        .encode(
          utf8.encode(
            jsonEncode({
              ...claims,
              'typ': type,
              'iat': _seconds(issuedAt),
              if (ttl != null) 'exp': _seconds(issuedAt.add(ttl)),
            }),
          ),
        )
        .replaceAll('=', '');
    return '$payload.${_signature(payload)}';
  }

  /// Returns the claims, or null when the token is forged, of another type or
  /// expired.
  Map<String, dynamic>? verify(String token, String type, {DateTime? now}) {
    final dot = token.indexOf('.');
    if (dot <= 0 || dot != token.lastIndexOf('.')) return null;
    final payload = token.substring(0, dot);
    if (!_equalInConstantTime(token.substring(dot + 1), _signature(payload))) {
      return null;
    }
    final Object? claims;
    try {
      claims = jsonDecode(utf8.decode(base64Url.decode(_padded(payload))));
    } on FormatException {
      return null;
    }
    if (claims is! Map<String, dynamic> || claims['typ'] != type) return null;
    final expiresAt = claims['exp'];
    if (expiresAt is int &&
        expiresAt <= _seconds((now ?? DateTime.now()).toUtc())) {
      return null;
    }
    return claims;
  }

  String _signature(String payload) => base64Url
      .encode(_hmac.convert(utf8.encode(payload)).bytes)
      .replaceAll('=', '');

  static int _seconds(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;

  static String _padded(String base64) =>
      base64.padRight((base64.length + 3) ~/ 4 * 4, '=');

  static bool _equalInConstantTime(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }
}
