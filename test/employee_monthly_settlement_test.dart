import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/employee/controllers/monthly_earnings_controller.dart';
import 'package:sixam_mart/features/employee/models/monthly_earnings_model.dart';
import 'package:sixam_mart/features/employee/screens/growth_specialist_earnings_screen.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/core/network/api_client.dart';

class _TestTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
        'ar_SA': {
          'earnings_and_dues': 'المستحقات والأرباح',
          'monthly_settlements_title': 'سجل التسويات الشهرية',
          'no_monthly_settlements_yet': 'لا توجد تسويات شهرية مسجلة حتى الآن',
          'settlement_gross_label': 'الإجمالي',
          'settlement_layer1_label': 'الراتب الأساسي',
          'settlement_layer2_label': 'حافز العقود',
          'settlement_layer3_label': 'عمولات الشبكة (L3)',
          'settlement_layer4_label': 'عمولات مباشرة (L4)',
          'settlement_adjustments_label': 'تسويات',
          'settlement_deductions_label': 'خصومات',
          'settlement_net_label': 'صافي المستحق',
          'settlement_ref_label': 'المرجع',
          'settlement_status_completed': 'تم الصرف',
          'settlement_status_partially_paid': 'مصروفة جزئياً',
          'settlement_status_approved': 'معتمدة بانتظار التحويل',
          'settlement_status_processing': 'جارٍ التحويل',
          'settlement_status_failed': 'فشل التحويل',
          'settlement_status_rejected': 'مرفوضة',
          'settlement_status_needs_correction': 'معادة للتصحيح',
          'settlement_status_pending_review': 'قيد المراجعة',
          'settlement_paid_label': 'المصروف',
          'settlement_reserved_awaiting_label': 'محجوز بانتظار التنفيذ',
          'settlement_transferring_label': 'جارٍ التحويل',
          'settlement_failed_unreleased_label': 'فاشل بحجز معلق',
          'settlement_remaining_label': 'المتبقي',
          'settlement_available_dispatch_label': 'المتاح للتنفيذ',
          'settlement_payments_history_title': 'سجل الدفعات',
          'payout_status_completed': 'مكتمل',
          'payout_status_approved': 'معتمدة بانتظار التحويل',
          'payout_status_processing': 'جارٍ التحويل',
          'payout_status_failed': 'فشل التحويل',
          'sar_short': 'ر.س',
          'available_for_withdrawal': 'المتاح للسحب',
          'under_processing_review': 'قيد المراجعة',
          'request_withdrawal_with_min': 'طلب سحب (حد أدنى @amount)',
          'min_withdrawal_prefix': 'الحد الأدنى',
          'my_monthly_kpi_card_title': 'بطاقة الأداء الشهرية',
          'my_monthly_kpi_card_subtitle': 'ملخص المؤشرات',
          'calc_method_title': 'طريقة الاحتساب',
          'deductions_and_shortfalls_title': 'الخصومات والساعات',
          'shortfall_hours_label': 'نقص الساعات',
          'hours_unit': 'ساعة',
          'deduction_days_label': 'أيام الخصم',
          'days_unit': 'يوم',
          'transactions_history_title': 'سجل العمليات',
          'view_all_label': 'عرض الكل',
          'no_transactions_yet': 'لا توجد عمليات بعد',
          'retry': 'إعادة المحاولة',
        },
        'en_US': {
          'earnings_and_dues': 'Earnings & Dues',
          'monthly_settlements_title': 'Monthly Settlements History',
          'settlement_gross_label': 'Gross',
          'settlement_layer1_label': 'Base Salary',
          'settlement_layer2_label': 'Contract Incentive',
          'settlement_layer3_label': 'Commission L3 (Network)',
          'settlement_layer4_label': 'Commission L4 (Direct)',
          'settlement_adjustments_label': 'Adjustments',
          'settlement_deductions_label': 'Deductions',
          'settlement_net_label': 'Net Payable',
          'settlement_ref_label': 'Reference',
          'settlement_status_completed': 'Paid',
        },
      };
}

class _FakeApiClient extends Fake implements ApiClient {}

class _FakeThemeController extends GetxController implements ThemeController {
  @override
  bool get darkTheme => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMonthlyEarningsController extends MonthlyEarningsController {
  _FakeMonthlyEarningsController() : super(apiClient: _FakeApiClient());

  @override
  Future<void> fetchMonthlyEarnings(String month) async {}

  @override
  Future<void> fetchWithdrawalInfo() async {}

  @override
  Future<void> fetchMonthlySettlements() async {}

  @override
  bool get isLoading => false;

  @override
  MonthlyEarningsModel? get earningsData => MonthlyEarningsModel.fromJson({
        'month_year': '2026-12',
        'total_confirmed_monthly_earnings': 2800.0,
        'layer1_salary': {'base_salary': 2000.0, 'adjusted_base_salary': 2000.0, 'working_days_in_month': 22, 'approved_leave_days': 0, 'effective_working_days': 22},
        'layer2_contract_incentive': {'confirmed_contract_incentive': 300.0},
        'layer3_network_income': {'total_amount': 300.0},
        'layer4_self_marketer_income': {'total_amount': 200.0},
      });

  @override
  List<dynamic> get monthlySettlements => [
        {
          'id': 10,
          'month_year': '2026-12',
          'settlement_status': 'completed',
          'gross_earnings': 2800.0,
          'layer1_salary': 2000.0,
          'layer2_incentive': 300.0,
          'layer3_network': 300.0,
          'layer4_direct': 200.0,
          'adjustments_total': 200.0,
          'deductions_total': 100.0,
          'net_payable_amount': 2900.0,
          'masked_iban': 'SA53••••0014',
          'bank_name': 'ANB',
          'payout_provider_reference': 'mock-ref-2900',
        },
      ];
}

class _ConfigurableMonthlyEarningsController extends MonthlyEarningsController {
  final List<dynamic> _settlements;
  _ConfigurableMonthlyEarningsController(this._settlements) : super(apiClient: _FakeApiClient());

  @override
  Future<void> fetchMonthlyEarnings(String month) async {}

  @override
  Future<void> fetchWithdrawalInfo() async {}

  @override
  Future<void> fetchMonthlySettlements() async {}

  @override
  bool get isLoading => false;

  @override
  MonthlyEarningsModel? get earningsData => MonthlyEarningsModel.fromJson({
        'month_year': '2026-12',
        'total_confirmed_monthly_earnings': 2800.0,
        'layer1_salary': {'base_salary': 2000.0, 'adjusted_base_salary': 2000.0, 'working_days_in_month': 22, 'approved_leave_days': 0, 'effective_working_days': 22},
        'layer2_contract_incentive': {'confirmed_contract_incentive': 300.0},
        'layer3_network_income': {'total_amount': 300.0},
        'layer4_self_marketer_income': {'total_amount': 200.0},
      });

  @override
  List<dynamic> get monthlySettlements => _settlements;
}

void main() {
  setUp(() {
    Get.reset();
    Get.put<ThemeController>(_FakeThemeController());
    Get.put<MonthlyEarningsController>(_FakeMonthlyEarningsController());
  });

  tearDown(() => Get.reset());

  testWidgets('renders 2900 SAR monthly settlement history in Arabic RTL with masked IBAN', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('ar', 'SA'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: GrowthSpecialistEarningsScreen(isRoot: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('سجل التسويات الشهرية'), findsOneWidget);
    expect(find.text('2026-12'), findsOneWidget);
    expect(find.text('تم الصرف'), findsOneWidget);
    expect(find.text('2900.00'), findsOneWidget);
    expect(find.text('الراتب الأساسي'), findsOneWidget);
    expect(find.text('حافز العقود'), findsOneWidget);
    expect(find.text('عمولات الشبكة (L3)'), findsOneWidget);
    expect(find.text('عمولات مباشرة (L4)'), findsOneWidget);
    expect(find.text('2000.00'), findsAtLeastNWidgets(2));
    expect(find.text('300.00'), findsAtLeastNWidgets(2));
    expect(find.text('200.00'), findsAtLeastNWidgets(1));
    expect(find.textContaining('2800.00'), findsOneWidget);
    expect(find.textContaining('+200.00'), findsOneWidget);
    expect(find.textContaining('-100.00'), findsOneWidget);
    expect(find.textContaining('SA53••••0014'), findsOneWidget);
    expect(find.textContaining('mock-ref-2900'), findsOneWidget);
  });

  testWidgets('renders 2900 SAR monthly settlement history in English LTR', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('en', 'US'),
        home: const Directionality(
          textDirection: TextDirection.ltr,
          child: GrowthSpecialistEarningsScreen(isRoot: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly Settlements History'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('2900.00'), findsOneWidget);
    expect(find.textContaining('SA53••••0014'), findsOneWidget);
  });

  testWidgets('renders partial payment history with withdrawal_request_id, SAR, localized status and date', (tester) async {
    Get.delete<MonthlyEarningsController>(force: true);
    Get.put<MonthlyEarningsController>(_ConfigurableMonthlyEarningsController([
      {
        'id': 12,
        'month_year': '2026-12',
        'settlement_status': 'partially_paid',
        'gross_earnings': 2800.0,
        'layer1_salary': 2000.0,
        'layer2_incentive': 300.0,
        'layer3_network': 300.0,
        'layer4_direct': 200.0,
        'adjustments_total': 200.0,
        'deductions_total': 100.0,
        'net_payable_amount': 2900.0,
        'paid_amount': 2500.0,
        'reserved_awaiting_execution_amount': 0.0,
        'transferring_amount': 0.0,
        'failed_unreleased_amount': 0.0,
        'remaining_amount': 400.0,
        'available_to_dispatch': 400.0,
        'payments': [
          {
            'id': 132,
            'withdrawal_request_id': 132,
            'amount': 2500.0,
            'month_year': '2026-12',
            'payout_status': 'completed',
            'transferred_at': '2026-12-30 08:15:00',
          },
        ],
      },
    ]));

    await tester.pumpWidget(
      GetMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('ar', 'SA'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: GrowthSpecialistEarningsScreen(isRoot: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مصروفة جزئياً'), findsOneWidget);
    expect(find.text('المصروف'), findsOneWidget);
    expect(find.text('2500.00'), findsOneWidget);
    expect(find.text('المتبقي'), findsOneWidget);
    expect(find.text('المتاح للتنفيذ'), findsOneWidget);
    expect(find.text('سجل الدفعات'), findsOneWidget);
    expect(find.textContaining('#132'), findsOneWidget);
    expect(find.textContaining('مكتمل'), findsOneWidget);
    expect(find.textContaining('2026-12-30'), findsOneWidget);
    expect(find.text('2500.00 ر.س'), findsOneWidget);
  });

  testWidgets('distinguishes approved-awaiting-execution from transferring and failed-unreleased balances', (tester) async {
    Get.delete<MonthlyEarningsController>(force: true);
    Get.put<MonthlyEarningsController>(_ConfigurableMonthlyEarningsController([
      {
        'id': 6,
        'month_year': '2026-12',
        'settlement_status': 'approved',
        'gross_earnings': 2800.0,
        'layer1_salary': 2000.0,
        'layer2_incentive': 300.0,
        'layer3_network': 300.0,
        'layer4_direct': 200.0,
        'adjustments_total': 200.0,
        'deductions_total': 100.0,
        'net_payable_amount': 2900.0,
        'paid_amount': 0.0,
        'reserved_awaiting_execution_amount': 1000.0,
        'transferring_amount': 900.0,
        'failed_unreleased_amount': 500.0,
        'remaining_amount': 2900.0,
        'available_to_dispatch': 500.0,
      },
    ]));

    await tester.pumpWidget(
      GetMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('ar', 'SA'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: GrowthSpecialistEarningsScreen(isRoot: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('معتمدة بانتظار التحويل'), findsOneWidget);
    expect(find.text('محجوز بانتظار التنفيذ'), findsOneWidget);
    expect(find.text('1000.00'), findsOneWidget);
    expect(find.text('جارٍ التحويل'), findsOneWidget);
    expect(find.text('900.00'), findsOneWidget);
    expect(find.text('فاشل بحجز معلق'), findsOneWidget);
    expect(find.text('500.00'), findsAtLeastNWidgets(2));
  });
}
