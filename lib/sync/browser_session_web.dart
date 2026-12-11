import 'package:web/web.dart' as web;

/// Clears every key of this origin's localStorage, including unsynced edits,
/// so the next account signed in on this browser starts from its own data.
void endBrowserSession(String logoutUrl) {
  web.window.localStorage.clear();
  web.window.location.assign(logoutUrl);
}
