import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/core/widgets/skeleton_loading_widgets.dart';
import 'package:sixam_mart/features/marketer/controllers/marketer_controller.dart';
import 'package:sixam_mart/features/employee/screens/account_frozen_screen.dart';
import 'package:sixam_mart/features/employee/screens/employee_main_screen.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_main_screen.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_intro_screen.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_pending_screen.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_freelance_offer_screen.dart';

/// In-app "Coupon Marketer" entry screen.
/// Supports notification deep-link arguments:
///   {'open_withdrawals': true, 'withdraw_request_id': int?, 'from_notification': bool?}
class MarketerScreen extends StatefulWidget {
  const MarketerScreen({super.key});

  @override
  State<MarketerScreen> createState() => _MarketerScreenState();
}

class _MarketerScreenState extends State<MarketerScreen> {
  bool _openWithdrawals = false;
  int? _targetWithdrawRequestId;
  bool _withdrawalsLoadedForDeepLink = false;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    if (args is Map) {
      _openWithdrawals = args['open_withdrawals'] == true;
      final rawId = args['withdraw_request_id'];
      if (rawId is int) {
        _targetWithdrawRequestId = rawId;
      } else if (rawId != null) {
        _targetWithdrawRequestId = int.tryParse(rawId.toString());
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = Get.find<MarketerController>();
      ctrl.loadDashboard();
      if (_openWithdrawals && !_withdrawalsLoadedForDeepLink) {
        _withdrawalsLoadedForDeepLink = true;
        ctrl.loadWithdrawals();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<MarketerController>(
      builder: (controller) {
        if (controller.isLoading && controller.data == null) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return Scaffold(
            backgroundColor: isDark ? const Color(0xFF121418) : Colors.white,
            body: SafeArea(
              child: SkeletonLoadingWidgets.employeeHomeSkeleton(isDark: isDark),
            ),
          );
        }

        if (controller.isRejectedSpecialistOfferedFreelance) {
          return const MarketerFreelanceOfferScreen();
        }

        switch (controller.status) {
          case 'approved':
            if (controller.isGrowthSpecialist) {
              return const EmployeeMainScreen();
            }
            return MarketerMainScreen(
              initialIndex: _openWithdrawals ? 2 : 0,
              openWithdrawalsOnLoad: _openWithdrawals,
              initialWithdrawRequestId: _targetWithdrawRequestId,
              key: ValueKey<String>(
                _openWithdrawals
                    ? 'marketer_main_wd_${_targetWithdrawRequestId ?? 0}'
                    : 'marketer_main_home',
              ),
            );
          case 'suspended':
          case 'frozen':
          case 'deactivate':
            return AccountFrozenScreen(
              freezeReason: controller.data?['freeze_reason']?.toString(),
            );
          case 'pending':
            return const MarketerPendingScreen();
          case 'none':
          case 'rejected':
          default:
            return const MarketerIntroScreen();
        }
      },
    );
  }
}
