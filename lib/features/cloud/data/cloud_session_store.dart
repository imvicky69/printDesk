import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/cloud_models.dart';

abstract interface class CloudSessionStore {
  Future<AuthSession?> load();
  Future<void> save(AuthSession? session);
}

class MemoryCloudSessionStore implements CloudSessionStore {
  AuthSession? _session;

  @override
  Future<AuthSession?> load() async => _session;

  @override
  Future<void> save(AuthSession? session) async {
    _session = session;
  }
}

class FileCloudSessionStore implements CloudSessionStore {
  Future<File> _resolveFile() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, 'printdesk_auth.json'));
  }

  @override
  Future<AuthSession?> load() async {
    try {
      final file = await _resolveFile();
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final session = AuthSession.fromJson(decoded);
      if (session.uid.isEmpty || session.refreshToken.isEmpty) return null;
      return session;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(AuthSession? session) async {
    final file = await _resolveFile();
    if (session == null) {
      if (await file.exists()) {
        await file.delete();
      }
      return;
    }
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(session.toJson()), flush: true);
  }
}
