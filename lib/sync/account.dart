import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'browser_session.dart';
import 'sync_service.dart';

class Account {
  const Account({required this.email, this.logoutUrl});

  final String email;
  final String? logoutUrl;
}

/// Web only: native builds have no proxy session to end. Null when the server
/// is unreachable or not configured, which hides sign-out.
final accountProvider = FutureProvider<Account?>((ref) async {
  if (!kIsWeb) return null;
  final settings = await ref.watch(syncSettingsProvider.future);
  if (!settings.enabled) return null;
  final base = settings.serverUrl!.trim();
  try {
    final response = await http
        .get(
          Uri.parse(base.endsWith('/') ? base : '$base/').resolve('api/v1/me'),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return null;
    final me = jsonDecode(response.body) as Map<String, dynamic>;
    return Account(
      email: me['email'] as String,
      logoutUrl: me['logoutUrl'] as String?,
    );
  } on Object {
    return null;
  }
});

/// Wipes local data and navigates away; overridden in tests.
final endBrowserSessionProvider = Provider<void Function(String logoutUrl)>(
  (_) => endBrowserSession,
);
