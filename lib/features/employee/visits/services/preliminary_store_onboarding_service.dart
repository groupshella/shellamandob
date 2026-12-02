import 'package:get/get.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/features/employee/visits/models/preliminary_store_qr_model.dart';
import 'package:sixam_mart/util/app_constants.dart';

class PreliminaryStoreOnboardingService {
  final ApiClient apiClient;

  PreliminaryStoreOnboardingService({required this.apiClient});

  /// Create or idempotently retry a preliminary store + canonical Unified Store QR.
  /// Supplying a stable [idempotencyKey] ensures offline sync retries never create duplicates.
  Future<PreliminaryStoreCreateResponse?> createPreliminaryStore({
    required String name,
    required int moduleId,
    required int zoneId,
    required String idempotencyKey,
    String? phone,
    String? email,
    String? address,
    double? latitude,
    double? longitude,
    String? commercialRegistrationNumber,
    bool confirmDistinctBranch = false,
  }) async {
    final body = <String, dynamic>{
      'name': name.trim(),
      'module_id': moduleId,
      'zone_id': zoneId,
      'idempotency_key': idempotencyKey.trim(),
      'confirm_distinct_branch': confirmDistinctBranch,
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (commercialRegistrationNumber != null &&
          commercialRegistrationNumber.trim().isNotEmpty)
        'commercial_registration_number': commercialRegistrationNumber.trim(),
    };

    final Response response = await apiClient.postData(
      AppConstants.marketerPreliminaryStoresUri,
      body,
      handleError: false,
    );

    if (response.body is Map<String, dynamic> &&
        (response.statusCode == 200 ||
            response.statusCode == 201 ||
            response.statusCode == 409)) {
      return PreliminaryStoreCreateResponse.fromJson(
        response.body as Map<String, dynamic>,
        statusCode: response.statusCode,
      );
    }
    return null;
  }

  Future<PreliminaryStoreQrModel?> getUnifiedStoreQr(int storeId) async {
    final Response response = await apiClient.getData(
      AppConstants.marketerPreliminaryStoreQrUri(storeId),
      handleError: false,
    );
    if (response.statusCode == 200 && response.body is Map<String, dynamic>) {
      return PreliminaryStoreQrModel.fromJson(
        response.body as Map<String, dynamic>,
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> issueMerchantClaimToken({
    required int storeId,
    String? intendedPhone,
    int ttlHours = 48,
  }) async {
    final res = await apiClient.postData(
      AppConstants.marketerPreliminaryStoreClaimTokenUri(storeId),
      <String, dynamic>{
        if (intendedPhone != null && intendedPhone.trim().isNotEmpty)
          'intended_phone': intendedPhone.trim(),
        'ttl_hours': ttlHours,
      },
      handleError: false,
    );
    if ((res.statusCode == 200 || res.statusCode == 201) && res.body is Map) {
      final data = res.body['data'];
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
    }
    return null;
  }

  Future<PreliminaryStoreQrModel?> markStoreContracted({
    required int storeId,
    String? reason,
    String? commercialRegistrationNumber,
    bool contractSignedConfirmed = true,
  }) async {
    final res = await apiClient.postData(
      AppConstants.marketerPreliminaryStoreContractUri(storeId),
      <String, dynamic>{
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        if (commercialRegistrationNumber != null &&
            commercialRegistrationNumber.trim().isNotEmpty)
          'commercial_registration_number': commercialRegistrationNumber.trim(),
        'contract_signed_confirmed': contractSignedConfirmed,
      },
      handleError: false,
    );
    if (res.statusCode == 200 && res.body is Map) {
      final data = res.body['data'];
      if (data is Map && data['unified_qr'] is Map) {
        return PreliminaryStoreQrModel.fromJson(
          Map<String, dynamic>.from(data['unified_qr'] as Map),
        );
      }
    }
    return null;
  }
}
