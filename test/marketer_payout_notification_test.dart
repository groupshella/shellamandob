import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/marketer/helpers/saudi_iban_validator.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_withdrawal_details_sheet.dart';
import 'package:sixam_mart/features/notification/domain/models/notification_body_model.dart';
import 'package:sixam_mart/features/notification/domain/models/notification_model.dart';
import 'package:sixam_mart/features/notification/helpers/notification_type_icon.dart';
import 'package:sixam_mart/helper/notification_helper.dart';

class _TestTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
        'ar': {
          'withdrawal_details_title': 'تفاصيل طلب السحب',
          'withdrawal_request_number': 'رقم الطلب',
          'withdrawal_bank': 'البنك',
          'withdrawal_iban': 'رقم الآيبان',
          'withdrawal_beneficiary': 'اسم المستفيد',
          'withdrawal_requested_at': 'تاريخ الطلب',
          'withdrawal_approved_at': 'تاريخ الاعتماد',
          'withdrawal_transferred_at': 'تاريخ تأكيد التحويل',
          'withdrawal_provider_ref': 'الرقم المرجعي للتحويل',
          'withdrawal_reason': 'السبب / الملاحظة',
        },
        'en': {
          'withdrawal_details_title': 'Withdrawal Details',
          'withdrawal_request_number': 'Request #',
          'withdrawal_bank': 'Bank',
          'withdrawal_iban': 'IBAN',
          'withdrawal_beneficiary': 'Beneficiary',
          'withdrawal_requested_at': 'Request Date',
          'withdrawal_approved_at': 'Approval Date',
          'withdrawal_transferred_at': 'Transfer Confirmation Date',
          'withdrawal_provider_ref': 'Transfer Reference',
          'withdrawal_reason': 'Reason / Note',
        },
      };
}

void main() {
  group('Marketer Payout Notification Routing & Models', () {
    test('NotificationBodyModel roundtrips marketer_payout and withdraw_request_id', () {
      final original = NotificationBodyModel(
        notificationType: NotificationType.marketer_payout,
        type: 'marketer_payout',
        withdrawRequestId: 42,
      );

      final json = original.toJson();
      final decoded = NotificationBodyModel.fromJson(json);

      expect(decoded.notificationType, NotificationType.marketer_payout);
      expect(decoded.type, 'marketer_payout');
      expect(decoded.withdrawRequestId, 42);
    });

    test('NotificationModel.Data parses withdraw_request_id and reference_id fallback', () {
      final model = NotificationModel.fromJson({
        'id': 99,
        'data': {
          'type': 'marketer_payout',
          'title': 'تم صرف التحويل',
          'description': 'تم تأكيد التحويل',
          'withdraw_request_id': '25',
        },
      });
      expect(model.data?.withdrawRequestId, 25);

      final fallbackModel = NotificationModel.fromJson({
        'id': 100,
        'data': {
          'type': 'marketer_payout_completed',
          'title': 'Done',
          'description': 'Paid',
          'reference_id': 31,
        },
      });
      expect(fallbackModel.data?.withdrawRequestId, 31);
    });

    test('NotificationHelper.convertNotification parses marketer_payout payload', () {
      final model = NotificationHelper.convertNotification({
        'type': 'marketer_payout',
        'withdraw_request_id': '17',
      });

      expect(model.notificationType, NotificationType.marketer_payout);
      expect(model.type, 'marketer_payout');
      expect(model.withdrawRequestId, 17);
    });

    test('NotificationTypeIcon resolves account_balance_outlined for marketer_payout', () {
      final notif = NotificationModel(
        id: 1,
        data: Data(
          type: 'marketer_payout',
          title: 'تم تأكيد صرف التحويل',
          description: 'تم تأكيد صرف مبلغ 200.00 ر.س',
        ),
      );

      final icon = NotificationTypeIcon.fromModel(notif);
      expect(icon.icon, Icons.account_balance_outlined);
    });
  });

  group('MarketerWithdrawalDetailsSheet', () {
    test('maskIban hides middle digits and never exposes full IBAN', () {
      const full = 'SA5330400108057386290014';
      final masked = MarketerWithdrawalDetailsSheet.maskIban(full);
      expect(masked, 'SA53 **** **** **** 0014');
      expect(masked.contains('08057386'), isFalse);
      expect(MarketerWithdrawalDetailsSheet.maskIban(null), '-');
    });

    testWidgets('renders full completed withdrawal details with masked IBAN in Arabic RTL', (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          translations: _TestTranslations(),
          locale: const Locale('ar'),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: MarketerWithdrawalDetailsSheet(
                withdrawal: {
                  'id': 7,
                  'amount': 200.0,
                  'status': 'completed',
                  'status_label_ar': 'مكتمل ومحوّل',
                  'status_label_en': 'Completed',
                  'bank_name': 'مصرف الراجحي',
                  'beneficiary_name': 'E2E Marketer',
                  'iban': 'SA5330400108057386290014',
                  'requested_at': '2026-12-30T01:00:00Z',
                  'approved_at': '2026-12-30T01:05:00Z',
                  'transferred_at': '2026-12-30T01:10:00Z',
                  'provider_reference': 'ref-777',
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تفاصيل طلب السحب'), findsOneWidget);
      expect(find.text('200'), findsOneWidget);
      expect(find.text('مكتمل ومحوّل'), findsOneWidget);
      expect(find.text('#7'), findsOneWidget);
      expect(find.text('مصرف الراجحي'), findsOneWidget);
      expect(find.text('SA53 **** **** **** 0014'), findsOneWidget);
      expect(find.text('SA5330400108057386290014'), findsNothing);
      expect(find.text('ref-777'), findsOneWidget);
      expect(find.text('تاريخ تأكيد التحويل'), findsOneWidget);
    });

    testWidgets('renders rejection reason in English LTR', (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          translations: _TestTranslations(),
          locale: const Locale('en'),
          home: const Directionality(
            textDirection: TextDirection.ltr,
            child: Scaffold(
              body: MarketerWithdrawalDetailsSheet(
                withdrawal: {
                  'id': 8,
                  'amount': 250.0,
                  'status': 'rejected',
                  'status_label_ar': 'مرفوض',
                  'status_label_en': 'Rejected',
                  'bank_name': 'Al Rajhi',
                  'iban': 'SA5330400108057386290014',
                  'rejection_reason': 'Invalid beneficiary data',
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Withdrawal Details'), findsOneWidget);
      expect(find.text('Rejected'), findsOneWidget);
      expect(find.text('Invalid beneficiary data'), findsOneWidget);
      expect(find.text('SA53 **** **** **** 0014'), findsOneWidget);
    });
  });

  group('Notification bell badge 0 -> 1 -> 0 lifecycle', () {
    testWidgets('hides badge at 0, shows red badge at 1, hides again at 0', (tester) async {
      final unreadCount = 0.obs;

      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: Obx(() {
              final count = unreadCount.value;
              return Stack(
                children: [
                  const Icon(Icons.notifications_outlined, key: Key('bell_icon')),
                  if (count > 0)
                    Container(
                      key: const Key('marketer_notification_badge'),
                      child: Text(count > 99 ? '99+' : '$count'),
                    ),
                ],
              );
            }),
          ),
        ),
      );

      // Initial state: 0 -> badge hidden
      expect(find.byKey(const Key('marketer_notification_badge')), findsNothing);

      // New notification arrives: 1 -> badge visible with "1"
      unreadCount.value = 1;
      await tester.pump();
      expect(find.byKey(const Key('marketer_notification_badge')), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      // Notification read: 0 -> badge hidden again
      unreadCount.value = 0;
      await tester.pump();
      expect(find.byKey(const Key('marketer_notification_badge')), findsNothing);
    });
  });

  group('SaudiIbanValidator', () {
    test('validates MOD-97 checksum, resolves bank code, and flags mismatches', () {
      const anbIban = 'SA5330400108057386290014';

      expect(SaudiIbanValidator.isValidSaudiFormat(anbIban), isTrue);
      expect(SaudiIbanValidator.hasValidChecksum(anbIban), isTrue);
      expect(SaudiIbanValidator.extractBankCode(anbIban), '30');
      expect(SaudiIbanValidator.resolveArabicBankName(anbIban), 'البنك العربي الوطني');
      expect(SaudiIbanValidator.isBankMismatch(anbIban, 'البنك العربي الوطني'), isFalse);
      expect(SaudiIbanValidator.isBankMismatch(anbIban, 'البنك الأهلي السعودي'), isTrue);

      // Invalid checksum must fail
      expect(SaudiIbanValidator.hasValidChecksum('SA5430400108057386290014'), isFalse);
    });
  });
}
