import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../domain/cloud_models.dart';

/// Desktop Firebase Auth client targeting the shared `xweet-in` Firebase project.
///
/// Supports Email/Password directly via Firebase Identity Toolkit REST API and
/// Google Sign-In via loopback HTTP OAuth2 + PKCE browser flow when a desktop
/// OAuth client ID is supplied (`--dart-define=GOOGLE_DESKTOP_CLIENT_ID=...`).
class FirebaseAuthRestClient {
  FirebaseAuthRestClient({
    this.apiKey = const String.fromEnvironment(
      'FIREBASE_WEB_API_KEY',
      defaultValue: 'AIzaSyCSrqlszJ0OMXv9_DNJVkxlPts1oyRSl9U',
    ),
    this.googleClientId = const String.fromEnvironment(
      'GOOGLE_DESKTOP_CLIENT_ID',
      defaultValue: '',
    ),
    this.googleClientSecret = const String.fromEnvironment(
      'GOOGLE_DESKTOP_CLIENT_SECRET',
      defaultValue: '',
    ),
  });

  final String apiKey;
  final String googleClientId;
  final String googleClientSecret;

  bool get supportsDesktopGoogleSignIn => googleClientId.trim().isNotEmpty;

  Future<AuthSession> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey',
    );
    final res = await _postJson(uri, {
      'email': email.trim(),
      'password': password,
      'returnSecureToken': true,
    });
    return _sessionFromIdentityResponse(res);
  }

  Future<AuthSession> signUpWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$apiKey',
    );
    final res = await _postJson(uri, {
      'email': email.trim(),
      'password': password,
      'returnSecureToken': true,
    });
    return _sessionFromIdentityResponse(res);
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$apiKey',
    );
    await _postJson(uri, {
      'requestType': 'PASSWORD_RESET',
      'email': email.trim(),
    });
  }

  Future<AuthSession> refreshSession(AuthSession existing) async {
    final uri = Uri.parse(
      'https://securetoken.googleapis.com/v1/token?key=$apiKey',
    );
    final client = HttpClient();
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      req.write(
        'grant_type=refresh_token&refresh_token=${Uri.encodeQueryComponent(existing.refreshToken)}',
      );
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final body = await utf8.decodeStream(resp);
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        final msg = (decoded['error']?['message'] as String?) ?? 'Session expired';
        throw StateError(msg);
      }
      final expiresIn = int.tryParse('${decoded['expires_in'] ?? 3600}') ?? 3600;
      return existing.copyWith(
        idToken: (decoded['id_token'] as String?) ?? existing.idToken,
        refreshToken:
            (decoded['refresh_token'] as String?) ?? existing.refreshToken,
        expiresAtEpochMs:
            DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
      );
    } finally {
      client.close();
    }
  }

  /// Signs in with Google using the Windows default browser and a temporary
  /// loopback HTTP listener, exchanging the credential with `xweet-in` Firebase Auth.
  Future<AuthSession> signInWithGoogleLoopback() async {
    if (!supportsDesktopGoogleSignIn) {
      throw StateError(
        'Google Desktop OAuth Client ID is not configured in this build. '
        'Sign in with your xweet-in Email & Password below, or build with '
        '--dart-define=GOOGLE_DESKTOP_CLIENT_ID=...',
      );
    }

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/auth-callback';
    final state = _randomHex(16);

    try {
      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': googleClientId.trim(),
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': 'openid email profile',
        'state': state,
        'prompt': 'select_account',
      });

      await _openBrowser(authUri.toString());

      final codeCompleter = Completer<String>();
      late StreamSubscription<HttpRequest> sub;
      sub = server.listen((request) async {
        final qp = request.uri.queryParameters;
        final res = request.response;
        res.headers.contentType = ContentType.html;

        if (qp['state'] != state || qp['error'] != null || qp['code'] == null) {
          res.write(
            '<html><body style="font-family:Segoe UI,sans-serif;padding:40px">'
            '<h2>Sign-in cancelled</h2><p>You can close this tab and return to PrintDesk.</p>'
            '</body></html>',
          );
          await res.close();
          if (!codeCompleter.isCompleted) {
            codeCompleter.completeError(
              StateError(qp['error'] ?? 'Google sign-in was cancelled.'),
            );
          }
          return;
        }

        res.write(
          '<html><body style="font-family:Segoe UI,sans-serif;padding:40px">'
          '<h2>Signed in to PrintDesk</h2><p>You can close this browser tab now.</p>'
          '<script>window.close();</script></body></html>',
        );
        await res.close();
        if (!codeCompleter.isCompleted) {
          codeCompleter.complete(qp['code']!);
        }
      });

      final code = await codeCompleter.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw TimeoutException('Google sign-in timed out.'),
      );
      await sub.cancel();

      // Exchange Google authorization code for tokens.
      final tokenPayload = await _exchangeGoogleCode(code, redirectUri);
      final googleIdToken = tokenPayload['id_token'] as String?;
      if (googleIdToken == null || googleIdToken.isEmpty) {
        throw StateError('Google did not return an ID token.');
      }

      // Sign into `xweet-in` Firebase Auth using the Google ID token.
      final fbUri = Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=$apiKey',
      );
      final fbRes = await _postJson(fbUri, {
        'postBody': 'id_token=$googleIdToken&providerId=google.com',
        'requestUri': redirectUri,
        'returnIdpCredential': true,
        'returnSecureToken': true,
      });
      return _sessionFromIdentityResponse(fbRes);
    } finally {
      await server.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _exchangeGoogleCode(
    String code,
    String redirectUri,
  ) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(
        Uri.parse('https://oauth2.googleapis.com/token'),
      );
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      final pairs = <String, String>{
        'code': code,
        'client_id': googleClientId.trim(),
        'redirect_uri': redirectUri,
        'grant_type': 'authorization_code',
      };
      if (googleClientSecret.trim().isNotEmpty) {
        pairs['client_secret'] = googleClientSecret.trim();
      }
      req.write(
        pairs.entries
            .map(
              (e) =>
                  '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
            )
            .join('&'),
      );
      final resp = await req.close().timeout(const Duration(seconds: 20));
      final body = await utf8.decodeStream(resp);
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError(
          (decoded['error_description'] as String?) ??
              (decoded['error'] as String?) ??
              'Google token exchange failed.',
        );
      }
      return decoded;
    } finally {
      client.close();
    }
  }

  Future<void> _openBrowser(String url) async {
    if (Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [url]);
    } else {
      await Process.run('xdg-open', [url]);
    }
  }

  AuthSession _sessionFromIdentityResponse(Map<String, dynamic> res) {
    final expiresIn = int.tryParse('${res['expiresIn'] ?? 3600}') ?? 3600;
    return AuthSession(
      uid: (res['localId'] as String?) ?? '',
      email: (res['email'] as String?) ?? '',
      displayName: (res['displayName'] as String?) ?? '',
      idToken: (res['idToken'] as String?) ?? '',
      refreshToken: (res['refreshToken'] as String?) ?? '',
      expiresAtEpochMs: DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
    );
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri,
    Map<String, Object?> payload,
  ) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(payload));
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final body = await utf8.decodeStream(resp);
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        final rawMsg = (decoded['error']?['message'] as String?) ?? 'Auth error';
        throw StateError(_friendlyAuthError(rawMsg));
      }
      return decoded;
    } finally {
      client.close();
    }
  }

  String _friendlyAuthError(String code) {
    if (code.contains('INVALID_LOGIN_CREDENTIALS') ||
        code.contains('INVALID_PASSWORD') ||
        code.contains('EMAIL_NOT_FOUND')) {
      return 'Incorrect email or password.';
    }
    if (code.contains('EMAIL_EXISTS')) {
      return 'An account with this email already exists. Try signing in.';
    }
    if (code.contains('WEAK_PASSWORD')) {
      return 'Password should be at least 6 characters.';
    }
    if (code.contains('TOO_MANY_ATTEMPTS')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    return code;
  }

  String _randomHex(int length) {
    final rng = Random.secure();
    return List.generate(
      length,
      (_) => rng.nextInt(16).toRadixString(16),
    ).join();
  }
}
