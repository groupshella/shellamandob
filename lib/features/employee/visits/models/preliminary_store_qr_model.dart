class PreliminaryStoreQrModel {
  final int qrId;
  final int storeId;
  final int? vendorId;
  final String storeName;
  final String token;
  final String? shortCode;
  final String? shortUrl;
  final String unifiedQrUrl;
  final String deepLink;
  final String lifecycleStage;
  final bool isContracted;
  final bool menuEnabled;
  final int? onboardedByMarketerId;

  const PreliminaryStoreQrModel({
    required this.qrId,
    required this.storeId,
    this.vendorId,
    required this.storeName,
    required this.token,
    this.shortCode,
    this.shortUrl,
    required this.unifiedQrUrl,
    required this.deepLink,
    required this.lifecycleStage,
    required this.isContracted,
    required this.menuEnabled,
    this.onboardedByMarketerId,
  });

  String get displayQrUrl =>
      (shortUrl != null && shortUrl!.isNotEmpty) ? shortUrl! : unifiedQrUrl;

  factory PreliminaryStoreQrModel.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;

    int parseInt(dynamic v, [int fallback = 0]) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '') ?? fallback;
    }

    int? parseNullableInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    bool parseBool(dynamic v, [bool fallback = false]) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) return v == '1' || v.toLowerCase() == 'true';
      return fallback;
    }

    return PreliminaryStoreQrModel(
      qrId: parseInt(data['qr_id']),
      storeId: parseInt(data['store_id']),
      vendorId: parseNullableInt(data['vendor_id']),
      storeName: (data['store_name'] ?? '').toString(),
      token: (data['token'] ?? data['referral_code'] ?? '').toString(),
      unifiedQrUrl: (data['unified_qr_url'] ?? '').toString(),
      shortCode: data['short_code']?.toString(),
      shortUrl: data['short_url']?.toString(),
      deepLink: (data['deep_link'] ?? '').toString(),
      lifecycleStage: (data['lifecycle_stage'] ?? 'preliminary').toString(),
      isContracted: parseBool(data['is_contracted']),
      menuEnabled: parseBool(data['menu_enabled']),
      onboardedByMarketerId: parseNullableInt(data['onboarded_by_marketer_id']),
    );
  }
}

class PreliminaryStoreCreateResponse {
  final bool created;
  final bool idempotentReplay;
  final bool duplicateDetected;
  final int? storeId;
  final PreliminaryStoreQrModel? unifiedQr;
  final List<Map<String, dynamic>> potentialDuplicates;

  const PreliminaryStoreCreateResponse({
    required this.created,
    required this.idempotentReplay,
    required this.duplicateDetected,
    this.storeId,
    this.unifiedQr,
    this.potentialDuplicates = const [],
  });

  factory PreliminaryStoreCreateResponse.fromJson(
    Map<String, dynamic> json, {
    int? statusCode,
  }) {
    final data = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : json;

    final rawDups = data['potential_duplicates'];
    final duplicates = rawDups is List
        ? rawDups.whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];

    final qrMap = data['unified_qr'];
    return PreliminaryStoreCreateResponse(
      created: data['created'] == true,
      idempotentReplay: data['idempotent_replay'] == true,
      duplicateDetected: statusCode == 409 ||
          json['code'] == 'potential_duplicate_store' ||
          data['duplicate_detected'] == true,
      storeId: data['store_id'] is int
          ? data['store_id'] as int
          : int.tryParse(data['store_id']?.toString() ?? ''),
      unifiedQr: qrMap is Map<String, dynamic>
          ? PreliminaryStoreQrModel.fromJson(qrMap)
          : null,
      potentialDuplicates: duplicates,
    );
  }
}
