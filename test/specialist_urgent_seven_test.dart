import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/employee/models/employee_shift_model.dart';
import 'package:sixam_mart/features/employee/reports/models/marketer_productivity_model.dart';
import 'package:sixam_mart/features/employee/visits/domain/models/contract_activation_model.dart';

void main() {
  group('Specialist App Urgent 7 — Models & Shift Counter', () {
    test('Item 6: EmployeeShiftModel liveShiftCounter formats HH:MM:SS accurately', () {
      const idle = EmployeeShiftModel(status: ShiftStatus.notStarted, actualWorkSeconds: 0);
      expect(idle.liveShiftCounter, '00:00:00');

      const active = EmployeeShiftModel(status: ShiftStatus.active, actualWorkSeconds: 3665);
      expect(active.liveShiftCounter, '01:01:05');
      expect(active.localizedWorkedTime, '01:01:05');

      const negativeSafe = EmployeeShiftModel(status: ShiftStatus.active, actualWorkSeconds: -10);
      expect(negativeSafe.liveShiftCounter, '00:00:00');
    });

    test('Item 5: DailyProductivityModel parses 3 visit grades breakdown', () {
      final model = DailyProductivityModel.fromJson({
        'date': '2026-12-19',
        'date_formatted': 'اليوم',
        'kpis': {
          'successful_visits': 7,
          'successful_visits_text': '7 زيارة',
          'work_hours': '4س 10د',
          'work_seconds': 15000,
          'warnings_count': 0,
          'warnings_text': '0 إنذار',
          'signed_contracts': 2,
          'signed_contracts_text': '2 اتفاقية',
        },
        'visit_grades': {
          'successful': 7,
          'effort': 4,
          'uncounted': 1,
        },
        'daily_target': {'target': 16, 'achieved': 7},
      });

      expect(model.visitGrades.successful, 7);
      expect(model.visitGrades.effort, 4);
      expect(model.visitGrades.uncounted, 1);
    });

    test('Item 7: ContractActivationModel parses neighborhood launch anchored 30-day window', () {
      final preLaunch = ContractActivationModel.fromJson({
        'store_id': 99,
        'store_name': 'سوبرماركت طويق',
        'contract_number': '#CTR-2026-0099',
        'signed_at': '2026-12-15T10:00:00Z',
        'zone_launch_date': '2027-01-01T00:00:00Z',
        'window_starts_at': '2027-01-01T00:00:00Z',
        'window_started': false,
        'expires_at': '2027-01-31T00:00:00Z',
        'elapsed_days': 0,
        'remaining_days': 30,
        'timer_color': 'green',
        'timer_status_text': 'تبدأ مهلة الـ 30 يوماً عند افتتاح الحي',
        'activation_status': 'pending',
        'progress_percentage': 0,
        'completed_items': 0,
        'total_items': 7,
        'items': [],
      });

      expect(preLaunch.windowStarted, isFalse);
      expect(preLaunch.zoneLaunchDate, isNotNull);
      expect(preLaunch.windowStartsAt, isNotNull);
      expect(preLaunch.remainingDays, 30);
      expect(preLaunch.elapsedDays, 0);
    });
  });
}
