class Config {
  const Config({
    required this.port,
    required this.databaseUrl,
    required this.userHeader,
    required this.webRoot,
    required this.corsOrigin,
    required this.maxBodyBytes,
    this.mcpSecret,
    this.publicUrl,
    this.logoutUrl,
    this.tlsCertificatePath,
    this.tlsPrivateKeyPath,
  });

  /// `DATABASE_URL=memory` selects the in-process store (development only).
  ///
  /// Throws [ArgumentError] when the MCP or TLS settings are incomplete.
  factory Config.fromEnv(Map<String, String> env) {
    final mcpSecret = env['MCP_SECRET'];
    final publicUrl = switch (env['PUBLIC_URL']) {
      null || '' => null,
      final url => Uri.parse(url),
    };
    if (mcpSecret != null) {
      if (mcpSecret.length < 32) {
        throw ArgumentError('MCP_SECRET must be at least 32 characters');
      }
      if (publicUrl == null) {
        throw ArgumentError('MCP_SECRET requires PUBLIC_URL');
      }
      if (publicUrl.scheme != 'https' &&
          !const {'localhost', '127.0.0.1'}.contains(publicUrl.host)) {
        throw ArgumentError('PUBLIC_URL must be https outside localhost');
      }
    }
    final tlsCertificatePath = env['TLS_CERT'];
    final tlsPrivateKeyPath = env['TLS_KEY'];
    if ((tlsCertificatePath == null) != (tlsPrivateKeyPath == null)) {
      throw ArgumentError('TLS_CERT and TLS_KEY must be set together');
    }
    return Config(
      port: int.parse(env['PORT'] ?? '8080'),
      databaseUrl: env['DATABASE_URL'] ?? 'memory',
      userHeader: (env['USER_HEADER'] ?? 'Remote-Email').toLowerCase(),
      webRoot: env['WEB_ROOT'],
      corsOrigin: env['CORS_ORIGIN'],
      maxBodyBytes: int.parse(env['MAX_BODY_BYTES'] ?? '${32 * 1024 * 1024}'),
      mcpSecret: mcpSecret,
      publicUrl: publicUrl,
      logoutUrl: switch (env['LOGOUT_URL']) {
        null || '' => null,
        final url => url,
      },
      tlsCertificatePath: tlsCertificatePath,
      tlsPrivateKeyPath: tlsPrivateKeyPath,
    );
  }

  final int port;
  final String databaseUrl;
  final String userHeader;
  final String? webRoot;
  final String? corsOrigin;
  final int maxBodyBytes;

  /// Enables `/mcp` and OAuth; signs every token, so rotating it revokes all.
  final String? mcpSecret;
  final Uri? publicUrl;

  /// The identity proxy's sign-out page, offered by the web app.
  final String? logoutUrl;
  final String? tlsCertificatePath;
  final String? tlsPrivateKeyPath;
}
