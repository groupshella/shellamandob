import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/features/employee/network/models/network_models.dart';
import 'package:sixam_mart/features/employee/services/gps_ping_queue_service.dart';
import 'package:sixam_mart/features/employee/visits/controllers/store_visits_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1 Growth Specialist Fixes (G03-G08 & My Network)', () {
    test('G04: Unresponsive visit cap defaults to 20 min, configurable, responsive uncapped', () {
      final ctrl = StoreVisitsController();
      expect(ctrl.unresponsiveVisitMaxMinutes, 20);
      expect(ctrl.computeCreditedVisitMinutes(35, isResponsive: false), 20);
      expect(ctrl.computeWastedVisitMinutes(35, isResponsive: false), 15);
      // Responsive visits are NEVER capped at 20 minutes
      expect(ctrl.computeCreditedVisitMinutes(45, isResponsive: true), 45);
      expect(ctrl.computeWastedVisitMinutes(45, isResponsive: true), 0);

      ctrl.configureUnresponsiveVisitMaxMinutes(25);
      expect(ctrl.unresponsiveVisitMaxMinutes, 25);
      expect(ctrl.computeCreditedVisitMinutes(30, isResponsive: false), 25);
      expect(ctrl.computeWastedVisitMinutes(30, isResponsive: false), 5);
    });

    test('G05: Smart Analysis defaults to disabled and can be toggled', () {
      final ctrl = StoreVisitsController();
      expect(ctrl.isSmartAnalysisEnabled, isFalse);
      ctrl.setSmartAnalysisEnabled(true);
      expect(ctrl.isSmartAnalysisEnabled, isTrue);
    });

    test('G06: All 4 domain error codes resolve safely without leaking stack traces', () {
      final ctrl = StoreVisitsController();

      for (final code in [
        'VISIT_OUTSIDE_STORE_RADIUS',
        'STORE_ALREADY_VISITED_TODAY',
        'DUPLICATE_PHONE',
        'DAILY_VISIT_LIMIT_REACHED',
      ]) {
        final res = Response(statusCode: 422, body: {'code': code});
        final msg = ctrl.resolveVisitErrorMessage(res);
        expect(msg, isNotEmpty);
        expect(msg.contains('Exception'), isFalse);
      }

      // Raw SQLSTATE / Exception must be sanitized
      final unsafeRes = Response(
        statusCode: 500,
        body: {'code': 'DUPLICATE_PHONE', 'message': 'SQLSTATE[23000]: Integrity constraint violation'},
      );
      final safeMsg = ctrl.resolveVisitErrorMessage(unsafeRes);
      expect(safeMsg.contains('SQLSTATE'), isFalse);
    });

    test('G08: GpsPingQueueService filters invalid coords, persists offline, and flushes in order', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final queue = GpsPingQueueService(prefs);

      // Reject 0,0 and poor accuracy (> 100m)
      expect(await queue.enqueue(lat: 0.0, lng: 0.0, accuracy: 10), isFalse);
      expect(await queue.enqueue(lat: 24.7136, lng: 46.6753, accuracy: 150), isFalse);
      expect(queue.pendingCount, 0);

      // Accept valid high-accuracy points
      expect(await queue.enqueue(lat: 24.7136, lng: 46.6753, accuracy: 8.5, speed: 5.2), isTrue);
      expect(await queue.enqueue(lat: 24.7150, lng: 46.6760, accuracy: 12.0, speed: 6.1), isTrue);
      expect(queue.pendingCount, 2);

      // Simulate network failure on 2nd ping -> 1st succeeds, 2nd stays queued
      int calls = 0;
      final sent = await queue.flush((ping) async {
        calls++;
        return calls == 1;
      });
      expect(sent, 1);
      expect(queue.pendingCount, 1);
      expect(queue.lastSuccessfulPingAt, isNotNull);

      // Retry succeeds
      final sent2 = await queue.flush((ping) async => true);
      expect(sent2, 1);
      expect(queue.pendingCount, 0);
    });

    test('My Network: NetworkOverviewModel & SupervisedMarketerModel parse backend contract', () {
      final overview = NetworkOverviewModel.fromJson({
        'total_sub_marketers': 12,
        'active_marketers_count': 9,
        'idle_marketers_count': 3,
        'today_network_customers': 18,
        'monthly_supervision_commission': 245.5,
        'supervision_commission_rate': 0.5,
        'direct_earnings': 120.0,
        'direct_customers_count': 6,
        'team_earnings': 245.5,
        'team_customers_count': 491,
        'growth_specialists_count': 2,
        'freelance_marketers_count': 7,
        'drivers_count': 3,
        'idle_marketers': [],
        'added_drivers': [],
      });
      expect(overview.totalSubMarketers, 12);
      expect(overview.supervisionCommissionRate, 0.5);

      final marketer = SupervisedMarketerModel.fromJson({
        'marketer_id': 42,
        'user_id': 99,
        'name': 'Ahmed',
        'phone': '+966500000000',
        'marketer_type': 'freelance',
        'status': 'approved',
        'daily_registration_rate_7d': 3.5,
        'total_referrals': 40,
        'qualified_customers_count': 35,
        'milestone_target': 300,
        'milestone_progress_pct': 11.67,
        'milestone_300_achieved': false,
        'is_idle': false,
        'days_since_last_registration': 1,
      });
      expect(marketer.marketerId, 42);
      expect(marketer.milestoneTarget, 300);
    });
  });
}
