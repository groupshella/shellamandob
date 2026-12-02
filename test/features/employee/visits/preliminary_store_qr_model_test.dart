import 'package:flutter_test/flutter_test.dart';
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
}
