import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_storage_service.dart';
import 'package:sixam_mart/features/employee/visits/models/preliminary_store_qr_model.dart';

void main() {
  test('PreliminaryStoreCreateResponse parses created & idempotent replay payloads', () {
    final created = PreliminaryStoreCreateResponse.fromJson({
      'status': 'success',
      'data': {
        'created': true,
        'idempotent_replay': false,
        'store_id': 9501,
        'unified_qr': {
          'qr_id': 11,
          'store_id': 9501,
          'vendor_id': null,
          'store_name': 'Al-Nakheel Grill',
          'token': 'deadbeef123456',
          'unified_qr_url': 'https://shellafood.com/store/9501?ref=deadbeef123456',
          'deep_link': 'shella://store/9501?ref=deadbeef123456',
          'lifecycle_stage': 'preliminary',
          'is_contracted': false,
          'menu_enabled': false,
          'onboarded_by_marketer_id': 88,
        },
      },
    }, statusCode: 201);

    expect(created.created, true);
    expect(created.duplicateDetected, false);
    expect(created.storeId, 9501);
    expect(created.unifiedQr?.token, 'deadbeef123456');
    expect(created.unifiedQr?.lifecycleStage, 'preliminary');
    expect(created.unifiedQr?.isContracted, false);
    expect(created.unifiedQr?.menuEnabled, false);
  });

  test('PreliminaryStoreCreateResponse parses 409 potential duplicate conflict', () {
    final conflict = PreliminaryStoreCreateResponse.fromJson({
      'status': 'conflict',
      'code': 'potential_duplicate_store',
      'data': {
        'potential_duplicates': [
          {'id': 9501, 'name': 'Al-Nakheel Grill', 'match_reason': 'commercial_registration_number'},
        ],
      },
    }, statusCode: 409);

    expect(conflict.duplicateDetected, true);
    expect(conflict.potentialDuplicates.length, 1);
    expect(conflict.potentialDuplicates.first['id'], 9501);
  });

  test('OfflineVisitStorageService persists preliminary store and reuses exact idempotency_key across restarts', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final key1 = await OfflineVisitStorageService.getOrCreatePreliminaryIdempotencyKey('visit-42');
    await OfflineVisitStorageService.savePendingPreliminaryStore(
      PendingPreliminaryStoreItem(
        idempotencyKey: key1,
        visitKey: 'visit-42',
        name: 'Offline Cafe',
        moduleId: 6,
        zoneId: 2,
        phone: '0501234567',
      ),
    );

    final key2 = await OfflineVisitStorageService.getOrCreatePreliminaryIdempotencyKey('visit-42');
    final pending = await OfflineVisitStorageService.getPendingPreliminaryStores();

    expect(key2, equals(key1));
    expect(pending.length, 1);
    expect(pending.first.idempotencyKey, equals(key1));
    expect(pending.first.name, 'Offline Cafe');

    await OfflineVisitStorageService.removePendingPreliminaryStore(key1);
    final afterSync = await OfflineVisitStorageService.getPendingPreliminaryStores();
    expect(afterSync, isEmpty);
  });

  test('OfflineVisitStorageService isolates pending preliminary stores by authenticated ownerUserId', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await OfflineVisitStorageService.savePendingPreliminaryStore(
      const PendingPreliminaryStoreItem(
        idempotencyKey: 'user-a-key',
        visitKey: 'visit-100',
        ownerUserId: '1328',
        name: 'GS A Store',
        moduleId: 6,
        zoneId: 2,
      ),
    );

    final forUserA = await OfflineVisitStorageService.getPendingPreliminaryStores(ownerUserId: '1328');
    final forUserB = await OfflineVisitStorageService.getPendingPreliminaryStores(ownerUserId: '9999');

    expect(forUserA.length, 1);
    expect(forUserA.first.name, 'GS A Store');
    expect(forUserB, isEmpty);
  });

  test('PreliminaryStoreQrModel prefers canonical shortUrl for displayQrUrl when present', () {
    final withShort = PreliminaryStoreCreateResponse.fromJson({
      'status': 'success',
      'data': {
        'created': true,
        'idempotent_replay': false,
        'store_id': 9502,
        'unified_qr': {
          'qr_id': 12,
          'store_id': 9502,
          'store_name': 'Short QR Cafe',
          'token': 'abc123',
          'unified_qr_url': 'https://shellafood.com/store/9502?ref=abc123',
          'short_code': 'K7M4P',
          'short_url': 'https://shellafood.com/q/K7M4P',
          'deep_link': 'shella://store/9502?ref=abc123',
          'lifecycle_stage': 'preliminary',
          'is_contracted': false,
          'menu_enabled': false,
        },
      },
    }, statusCode: 201);

    expect(withShort.unifiedQr?.shortCode, 'K7M4P');
    expect(withShort.unifiedQr?.shortUrl, 'https://shellafood.com/q/K7M4P');
    expect(withShort.unifiedQr?.displayQrUrl, 'https://shellafood.com/q/K7M4P');

    final withoutShort = PreliminaryStoreCreateResponse.fromJson({
      'status': 'success',
      'data': {
        'created': true,
        'store_id': 9503,
        'unified_qr': {
          'qr_id': 13,
          'store_id': 9503,
          'store_name': 'Legacy QR Cafe',
          'token': 'xyz789',
          'unified_qr_url': 'https://shellafood.com/store/9503?ref=xyz789',
          'deep_link': 'shella://store/9503?ref=xyz789',
          'lifecycle_stage': 'preliminary',
        },
      },
    }, statusCode: 200);

    expect(withoutShort.unifiedQr?.shortUrl, isNull);
    expect(
      withoutShort.unifiedQr?.displayQrUrl,
      'https://shellafood.com/store/9503?ref=xyz789',
    );
  });
}
