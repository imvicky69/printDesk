import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/cloud_models.dart';

class PrintDeskCloudException implements Exception {
  PrintDeskCloudException(
    this.message, {
    this.statusCode = 500,
    this.needsOnboarding = false,
  });

  final String message;
  final int statusCode;
  final bool needsOnboarding;

  @override
  String toString() => message;
}

class PrintDeskCloudClient {
  PrintDeskCloudClient({
    this.apiBase = const String.fromEnvironment(
      'PRINTDESK_API_BASE',
      defaultValue: 'https://api.xweet.in/v1/printdesk',
    ),
  });

  final String apiBase;

  String get _cleanBase => apiBase.replaceAll(RegExp(r'/$'), '');

  Future<CloudShopProfile> fetchMyShop(String idToken) async {
    final json = await _requestJson(
      'GET',
      '/me/shop',
      idToken: idToken,
    );
    return CloudShopProfile.fromJson(
      (json['shop'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<CloudShopProfile> bootstrapShop({
    required String idToken,
    required String shopName,
    required String slug,
    String city = '',
    String phone = '',
  }) async {
    final json = await _requestJson(
      'POST',
      '/shops/bootstrap',
      idToken: idToken,
      body: {
        'shopName': shopName,
        'slug': slug,
        'city': city,
        'phone': phone,
      },
    );
    return CloudShopProfile.fromJson(
      (json['shop'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<CloudShopProfile> updateMyShop({
    required String idToken,
    String? shopName,
    String? slug,
    bool? isAcceptingJobs,
  }) async {
    final body = <String, Object?>{};
    if (shopName != null) body['shopName'] = shopName;
    if (slug != null) body['slug'] = slug;
    if (isAcceptingJobs != null) body['isAcceptingJobs'] = isAcceptingJobs;

    final json = await _requestJson(
      'PATCH',
      '/me/shop',
      idToken: idToken,
      body: body,
    );
    return CloudShopProfile.fromJson(
      (json['shop'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<CloudPrintJob>> fetchQueuedJobs(String idToken) async {
    final json = await _requestJson(
      'GET',
      '/me/jobs?status=queued',
      idToken: idToken,
    );
    final raw = (json['jobs'] as List<dynamic>?) ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CloudPrintJob.fromJson)
        .toList(growable: false);
  }

  Future<void> ackJob({
    required String idToken,
    required String jobId,
    required String status,
    bool purgeFromCloud = true,
  }) async {
    await _requestJson(
      'POST',
      '/me/jobs/$jobId/ack',
      idToken: idToken,
      body: {
        'status': status,
        'purgeFromCloud': purgeFromCloud,
      },
    );
  }

  Future<String> downloadJobItemToLocal({
    required String downloadUrl,
    required String tokenCode,
    required String fileName,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final safeToken = tokenCode.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final intakeDir = Directory(p.join(tempDir.path, 'printdesk_cloud_intake'));
    await intakeDir.create(recursive: true);
    final outFile = File(
      p.join(
        intakeDir.path,
        '${safeToken}_${DateTime.now().millisecondsSinceEpoch}_$safeName',
      ),
    );

    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(downloadUrl));
      final resp = await req.close().timeout(const Duration(seconds: 45));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw PrintDeskCloudException(
          'Failed to download customer file (HTTP ${resp.statusCode})',
          statusCode: resp.statusCode,
        );
      }
      final sink = outFile.openWrite();
      await resp.pipe(sink);
      return outFile.path;
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    required String idToken,
    Map<String, Object?>? body,
  }) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse('$_cleanBase$path');
      final req = await client.openUrl(method, uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
      req.headers.contentType = ContentType.json;
      if (body != null) {
        req.write(jsonEncode(body));
      }
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final raw = await utf8.decodeStream(resp);
      final decoded = raw.trim().isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(raw) as Map<String, dynamic>);

      if (resp.statusCode < 200 || resp.statusCode >= 300 || decoded['ok'] == false) {
        throw PrintDeskCloudException(
          (decoded['error'] as String?) ?? 'Cloud request failed (${resp.statusCode})',
          statusCode: resp.statusCode,
          needsOnboarding: decoded['needsOnboarding'] == true,
        );
      }
      return decoded;
    } finally {
      client.close();
    }
  }
}
