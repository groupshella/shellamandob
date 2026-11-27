import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/employee/visits/controllers/store_visits_controller.dart';
import 'package:sixam_mart/features/employee/visits/domain/visit_data_validator.dart';
import 'package:sixam_mart/features/employee/visits/models/store_visit_model.dart';

Map<String, dynamic> _visitJson({Map<String, dynamic> extra = const {}}) => {
      'id': 401,
      'store_name': 'محل تجربة',
      'manager_name': 'أحمد',
      'phone': '0551234567',
      'address': 'الرياض',
      'latitude': '24.58446',
      'longitude': '46.58726',
      'distance_km': '0.00',
      'pipeline_step': 'interested',
      'visit_status': 'follow_up',
      'visit_date': '2026-11-26',
      ...extra,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('follow-up time', () {
    test('the time of next_follow_up_date survives parsing', () {
      final v = StoreVisitModel.fromJson(_visitJson(extra: {'next_follow_up_date': '2026-11-28 14:10:00'}));
      expect(v.nextFollowUpDate, isNotNull);
      expect(v.nextFollowUpDate!.hour, 14);
      expect(v.nextFollowUpDate!.minute, 10);
    });
  });

  group('distance', () {
    test('a server distance of 0 is shown as "-" instead of "0.0"', () {
      final c = StoreVisitsController();
      final v = StoreVisitModel.fromJson(_visitJson());
      expect(c.distanceText(v), '-');
    });

    test('a real server distance is still shown', () {
      final c = StoreVisitsController();
      final v = StoreVisitModel.fromJson(_visitJson(extra: {'distance_km': '2.40'}));
      expect(c.distanceText(v), '2.4');
    });
  });

  group('pipeline step', () {
    test('interested is not parsed as a signed contract', () {
      final v = StoreVisitModel.fromJson(_visitJson());
      expect(v.pipelineStep, StorePipelineStep.interested);
    });

    test('snake_case and legacy camelCase both map to contractSigned', () {
      expect(StorePipelineStep.fromApi('contract_signed'), StorePipelineStep.contractSigned);
      expect(StorePipelineStep.fromApi('contractSigned'), StorePipelineStep.contractSigned);
      expect(StorePipelineStep.contractSigned.apiValue, 'contract_signed');
    });
  });

  group('visit data validation', () {
    test('fake CR numbers are rejected, real ones accepted', () {
      expect(VisitDataValidator.isFakeSequence('1234567890'), isTrue);
      expect(VisitDataValidator.isFakeSequence('0000000000'), isTrue);
      expect(VisitDataValidator.isFakeSequence('7041312112'), isFalse);
    });

    test('Saudi mobiles are normalized and fake ones rejected', () {
      expect(VisitDataValidator.normalizeSaudiMobile('+966 56 911 3847'), '0569113847');
      expect(VisitDataValidator.normalizeSaudiMobile('0512345678'), isNull);
      expect(VisitDataValidator.normalizeSaudiMobile('0451234567'), isNull);
    });
  });
}
