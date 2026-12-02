/// Domain models for PrintDesk cloud authentication, shop profile, 15-day
/// trial status, and customer QR upload jobs.
library;

class AuthSession {
  const AuthSession({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.idToken,
    required this.refreshToken,
    required this.expiresAtEpochMs,
  });

  final String uid;
  final String email;
  final String displayName;
  final String idToken;
  final String refreshToken;
  final int expiresAtEpochMs;

  bool get isTokenExpiringSoon =>
      DateTime.now().millisecondsSinceEpoch >= expiresAtEpochMs - 60000;

  AuthSession copyWith({
    String? idToken,
    String? refreshToken,
    int? expiresAtEpochMs,
  }) {
    return AuthSession(
      uid: uid,
      email: email,
      displayName: displayName,
      idToken: idToken ?? this.idToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAtEpochMs: expiresAtEpochMs ?? this.expiresAtEpochMs,
    );
  }

  Map<String, Object?> toJson() => {
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'idToken': idToken,
        'refreshToken': refreshToken,
        'expiresAtEpochMs': expiresAtEpochMs,
      };

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      uid: (json['uid'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? '',
      idToken: (json['idToken'] as String?) ?? '',
      refreshToken: (json['refreshToken'] as String?) ?? '',
      expiresAtEpochMs: (json['expiresAtEpochMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class ShopPlanInfo {
  const ShopPlanInfo({
    required this.planId,
    required this.planName,
    required this.status,
    required this.isTrial,
    required this.isExpired,
    required this.canAcceptCloudUploads,
    required this.daysRemaining,
    this.trialEndsAt,
  });

  final String planId;
  final String planName;
  final String status;
  final bool isTrial;
  final bool isExpired;
  final bool canAcceptCloudUploads;
  final int daysRemaining;
  final String? trialEndsAt;

  factory ShopPlanInfo.fromJson(Map<String, dynamic> json) {
    return ShopPlanInfo(
      planId: (json['planId'] as String?) ?? 'trial_15d',
      planName: (json['planName'] as String?) ?? '15-Day Shop Trial',
      status: (json['status'] as String?) ?? 'trialing',
      isTrial: (json['isTrial'] as bool?) ?? true,
      isExpired: (json['isExpired'] as bool?) ?? false,
      canAcceptCloudUploads: (json['canAcceptCloudUploads'] as bool?) ?? true,
      daysRemaining: (json['daysRemaining'] as num?)?.toInt() ?? 15,
      trialEndsAt: json['trialEndsAt'] as String?,
    );
  }
}

class CloudShopProfile {
  const CloudShopProfile({
    required this.shopId,
    required this.shopName,
    required this.slug,
    required this.city,
    required this.phone,
    required this.isAcceptingJobs,
    required this.plan,
    this.bwPerPage = 2,
    this.colorPerPage = 10,
    this.passportSheet4x6 = 40,
  });

  final String shopId;
  final String shopName;
  final String slug;
  final String city;
  final String phone;
  final bool isAcceptingJobs;
  final ShopPlanInfo plan;
  final double bwPerPage;
  final double colorPerPage;
  final double passportSheet4x6;

  String publicCounterUrl({String webBase = 'https://print.xweet.in'}) {
    final cleanBase = webBase.replaceAll(RegExp(r'/$'), '');
    return '$cleanBase/s/$slug';
  }

  factory CloudShopProfile.fromJson(Map<String, dynamic> json) {
    final counter = (json['counterSettings'] as Map<String, dynamic>?) ?? const {};
    final pricing = (counter['pricing'] as Map<String, dynamic>?) ?? const {};
    return CloudShopProfile(
      shopId: (json['shopId'] as String?) ?? '',
      shopName: (json['shopName'] as String?) ?? '',
      slug: (json['slug'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      isAcceptingJobs: (json['isAcceptingJobs'] as bool?) ?? true,
      plan: ShopPlanInfo.fromJson(
        (json['plan'] as Map<String, dynamic>?) ?? const {},
      ),
      bwPerPage: (pricing['bwPerPage'] as num?)?.toDouble() ?? 2,
      colorPerPage: (pricing['colorPerPage'] as num?)?.toDouble() ?? 10,
      passportSheet4x6: (pricing['passportSheet4x6'] as num?)?.toDouble() ?? 40,
    );
  }
}

class CloudJobItem {
  const CloudJobItem({
    required this.itemId,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.intent,
    required this.options,
    this.downloadUrl,
  });

  final String itemId;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String intent; // 'document' | 'passport_photo'
  final Map<String, dynamic> options;
  final String? downloadUrl;

  bool get isPassportPhoto => intent == 'passport_photo';

  factory CloudJobItem.fromJson(Map<String, dynamic> json) {
    return CloudJobItem(
      itemId: (json['itemId'] as String?) ?? '',
      fileName: (json['fileName'] as String?) ?? 'document',
      mimeType: (json['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      intent: (json['intent'] as String?) ?? 'document',
      options: (json['options'] as Map<String, dynamic>?) ?? const {},
      downloadUrl: json['downloadUrl'] as String?,
    );
  }
}

class CloudPrintJob {
  const CloudPrintJob({
    required this.jobId,
    required this.tokenCode,
    required this.customerName,
    required this.customerNote,
    required this.status,
    required this.items,
  });

  final String jobId;
  final String tokenCode;
  final String customerName;
  final String customerNote;
  final String status;
  final List<CloudJobItem> items;

  factory CloudPrintJob.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return CloudPrintJob(
      jobId: (json['jobId'] as String?) ?? '',
      tokenCode: (json['tokenCode'] as String?) ?? '#--',
      customerName: (json['customerName'] as String?) ?? 'Walk-in Customer',
      customerNote: (json['customerNote'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'queued',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(CloudJobItem.fromJson)
          .toList(growable: false),
    );
  }
}
