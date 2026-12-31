import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/core/widgets/skeleton_loading_widgets.dart';
import 'package:sixam_mart/features/language/controllers/language_controller.dart';
import 'package:sixam_mart/features/marketer/controllers/marketer_controller.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_commissions_screen.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_bank_transfer_sheet.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_pending_balance_sheet.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_withdrawal_details_sheet.dart';
import 'package:sixam_mart/features/marketer/widgets/sar_currency_widget.dart';

class MarketerWalletScreen extends StatefulWidget {
  final bool isRoot;
  final bool openWithdrawalsOnLoad;
  final int? initialWithdrawRequestId;
  const MarketerWalletScreen({
    super.key,
    this.isRoot = false,
    this.openWithdrawalsOnLoad = false,
    this.initialWithdrawRequestId,
  });

  @override
  State<MarketerWalletScreen> createState() => _MarketerWalletScreenState();
}

class _MarketerWalletScreenState extends State<MarketerWalletScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);
  static const Color _darkText = Color(0xFF111B18);
  bool _handledWithdrawDeepLink = false;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    final bool shouldOpenWithdrawals = widget.openWithdrawalsOnLoad ||
        (args is Map && args['open_withdrawals'] == true);
    int? targetWithdrawId = widget.initialWithdrawRequestId;
    if (targetWithdrawId == null && args is Map) {
      final rawId = args['withdraw_request_id'];
      targetWithdrawId = rawId is int ? rawId : int.tryParse('${rawId ?? ''}');
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !Get.isRegistered<MarketerController>()) return;
      final ctrl = Get.find<MarketerController>();
      await ctrl.loadWithdrawals();
      if (!mounted || !shouldOpenWithdrawals || _handledWithdrawDeepLink) return;
      _handledWithdrawDeepLink = true;

      if (targetWithdrawId != null && targetWithdrawId > 0) {
        final match = ctrl.withdrawals.firstWhereOrNull(
          (item) => int.tryParse('${item['id'] ?? ''}') == targetWithdrawId,
        );
        if (match != null) {
          MarketerWithdrawalDetailsSheet.show(context, match);
        } else {
          showCustomSnackBar('withdrawal_not_found'.tr, isError: true);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;

        return GetBuilder<LocalizationController>(
          builder: (locCtrl) {
            return Scaffold(
              backgroundColor: isDark ? const Color(0xFF121418) : Colors.white,
              appBar: AppBar(
                backgroundColor: isDark ? const Color(0xFF121418) : Colors.white,
                elevation: 0,
                centerTitle: true,
                automaticallyImplyLeading: !widget.isRoot,
                leading: widget.isRoot
                    ? null
                    : IconButton(
                        onPressed: () => Get.back(),
                        icon: Icon(
                          locCtrl.isLtr ? IconlyLight.arrowLeft2 : IconlyLight.arrowRight2,
                          color: isDark ? Colors.white : _darkText,
                        ),
                      ),
                title: Text(
                  'wallet_title'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : _darkText,
                  ),
                ),
              ),
              body: SafeArea(
                child: GetBuilder<MarketerController>(
                  builder: (c) {
                    if (c.isLoading && c.data == null) {
                      return SkeletonLoadingWidgets.vacationsSkeleton(isDark: isDark);
                    }
                    final filtered = c.transactions;

                    return RefreshIndicator(
                      color: _primaryGreen,
                      onRefresh: () async {
                        await Future.wait([
                          c.loadDashboard(),
                          c.loadWithdrawals(),
                        ]);
                      },
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Hero Gradient Balance Card (Figma 10055:44761)
                            _buildHeroBalanceCard(context, c, isDark),
                            const SizedBox(height: 16),

                            // 2. Direct & Team Earnings Cards (Figma 10055:44780 & 10055:44795)
                            _buildDualEarningsCards(c, isDark),
                            const SizedBox(height: 20),

                            // 3. Recent Commissions Card (Figma 10055:44854 — header + list inside one white card)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1C2028) : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF3F4F6),
                                ),
                                boxShadow: isDark
                                    ? null
                                    : const [
                                        BoxShadow(
                                          color: Color(0x0A000000),
                                          blurRadius: 12,
                                          offset: Offset(0, 4),
                                        ),
                                      ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'recent_commissions_title'.tr,
                                        style: TextStyle(
                                          fontFamily: 'Tajawal',
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: isDark ? Colors.white : _darkText,
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: () => Get.to(() => const MarketerCommissionsScreen()),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isDark ? const Color(0xFF252B37) : const Color(0xFFF6F5F8),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            'view_all'.tr,
                                            style: const TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: _primaryGreen,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  if (filtered.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 28),
                                      child: Column(
                                        children: [
                                          Icon(
                                            IconlyLight.document,
                                            size: 44,
                                            color: isDark ? const Color(0xFF4B5563) : const Color(0xFFD1D5DB),
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            'no_transactions_yet'.tr,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 14,
                                              color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    ListView.separated(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      itemCount: filtered.length > 5 ? 5 : filtered.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 16,
                                        color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF3F4F6),
                                      ),
                                      itemBuilder: (context, index) {
                                        final item = filtered[index];
                                        final hasPaid = item['has_paid'] == true || item['status'] == 'paid';
                                        final reward = double.tryParse('${item['reward'] ?? 1.0}') ?? 1.0;
                                        final customer = (item['customer'] ?? 'customer'.tr).toString();
                                        final title = (item['title'] ?? 'referral_commission_title'.tr).toString();
                                        final date = (item['date'] ?? '').toString();
                                        final time = (item['time'] ?? '').toString();

                                        return Row(
                                          children: [
                                            Container(
                                              width: 42,
                                              height: 42,
                                              decoration: BoxDecoration(
                                                color: hasPaid
                                                    ? (isDark ? const Color(0xFF1E3A24) : const Color(0xFFEBFEEB))
                                                    : (isDark ? const Color(0xFF3A2E14) : const Color(0xFFFEF3C7)),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Center(
                                                child: SvgPicture.asset(
                                                  hasPaid
                                                      ? 'assets/image/figma_comm_coin_green.svg'
                                                      : 'assets/image/figma_comm_coin_amber.svg',
                                                  width: 22,
                                                  height: 22,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    title,
                                                    style: TextStyle(
                                                      fontFamily: 'Tajawal',
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w700,
                                                      color: isDark ? Colors.white : _darkText,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '$customer • $date $time',
                                                    style: const TextStyle(
                                                      fontFamily: 'Tajawal',
                                                      fontSize: 11,
                                                      color: Color(0xFF9CA3AF),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '+${reward.toStringAsFixed(reward.truncateToDouble() == reward ? 0 : 2)}',
                                                  style: TextStyle(
                                                    fontFamily: 'Tajawal',
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w700,
                                                    color: hasPaid
                                                        ? _primaryGreen
                                                        : const Color(0xFFD97706),
                                                  ),
                                                ),
                                                const SizedBox(width: 3),
                                                SarCurrencyWidget(
                                                  size: 12,
                                                  color: hasPaid
                                                      ? _primaryGreen
                                                      : const Color(0xFFD97706),
                                                ),
                                              ],
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // 4. Withdrawal History Card (real data, opens details sheet)
                            _buildWithdrawalHistoryCard(context, c, isDark),
                            SizedBox(height: widget.isRoot ? 104 : 24),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------- 1. Hero Balance Card (Figma 10055:44761)
  Widget _buildHeroBalanceCard(BuildContext context, MarketerController c, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: const Alignment(0.03, 0.03),
          end: const Alignment(0.93, 1.00),
          colors: isDark
              ? const [
                  Color(0xFF221A35),
                  Color(0xFF162D1D),
                  Color(0xFF221A35),
                ]
              : const [
                  Color(0xFFDFD3F5),
                  Color(0xFFEBFEEB),
                  Color(0xFFDFD3F5),
                ],
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Inner Glass Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: ShapeDecoration(
              color: isDark
                  ? const Color(0xFF1C2028).withValues(alpha: 0.6)
                  : Colors.white.withValues(alpha: 0.42),
              shape: RoundedRectangleBorder(
                side: BorderSide(
                  width: 0.80,
                  color: isDark ? const Color(0xFF2C3240) : Colors.white,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'current_balance'.tr,
                  style: TextStyle(
                    color: isDark ? Colors.white : _darkText,
                    fontSize: 16,
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SarCurrencyWidget(size: 28, color: isDark ? Colors.white : _darkText),
                      const SizedBox(width: 8),
                      Text(
                        c.balance.toStringAsFixed(c.balance.truncateToDouble() == c.balance ? 0 : 2),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _primaryGreen,
                          fontSize: 36,
                          fontFamily: 'Tajawal',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3 Mini Cards Row (Figma 10055:44775 RTL order: Right=Today's Customers, Center=Pending Balance, Left=Bank Transfer)
          Row(
            children: [
              // Card 1 (Right in RTL): Today's Customers
              Expanded(
                child: Container(
                  height: 80,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  clipBehavior: Clip.antiAlias,
                  decoration: ShapeDecoration(
                    color: isDark ? const Color(0xFF1C2028) : const Color(0xFFF6F5F8),
                    shape: RoundedRectangleBorder(
                      side: BorderSide(
                        width: 1,
                        color: isDark ? const Color(0xFF2C3240) : const Color(0x1E555555),
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    shadows: const [
                      BoxShadow(
                        color: Color(0x07000000),
                        blurRadius: 8.90,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'today_customers'.tr,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white : _darkText,
                          fontSize: 12,
                          fontFamily: 'Tajawal',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${c.todayReferred} ${'customer'.tr}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white : _darkText,
                          fontSize: 15,
                          fontFamily: 'Tajawal',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Card 2 (Center): Pending Balance
              Expanded(
                child: GestureDetector(
                  onTap: () => MarketerPendingBalanceSheet.show(context),
                  child: Container(
                    height: 80,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      color: isDark ? const Color(0xFF1C2028) : const Color(0xFFF6F5F8),
                      shape: RoundedRectangleBorder(
                        side: BorderSide(
                          width: 1,
                          color: isDark ? const Color(0xFF2C3240) : const Color(0x1E555555),
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      shadows: const [
                        BoxShadow(
                          color: Color(0x07000000),
                          blurRadius: 8.90,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'pending_balance'.tr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? Colors.white : _darkText,
                            fontSize: 12,
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              c.pendingBalance.toStringAsFixed(0),
                              style: TextStyle(
                                color: isDark ? Colors.white : _darkText,
                                fontSize: 18,
                                fontFamily: 'Tajawal',
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 4),
                            SarCurrencyWidget(size: 13, color: isDark ? Colors.white : _darkText),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.pendingBalance > 0
                              ? (c.pendingDays > 0
                                  ? '${'remaining_days'.tr} ${c.pendingDays} ${'days'.tr}'
                                  : 'under_review'.tr)
                              : 'no_pending_balance'.tr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF555555),
                            fontSize: 9,
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Card 3 (Left in RTL): Bank Transfer (Green CTA card)
              Expanded(
                child: GestureDetector(
                  onTap: () => MarketerBankTransferSheet.show(context),
                  child: Container(
                    height: 80,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      color: _primaryGreen,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      shadows: const [
                        BoxShadow(
                          color: Color(0x07000000),
                          blurRadius: 8.90,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'bank_transfer'.tr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'bank_transfer_min_desc'.tr,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------- 2. Dual Earnings Cards (Figma 10055:44799 — centered vertical layout)
  Widget _buildDualEarningsCards(MarketerController c, bool isDark) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Direct Earnings Card (Right in RTL)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF162D1D) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF2C3240) : const Color(0x5530913F),
                ),
                boxShadow: isDark
                    ? null
                    : const [
                        BoxShadow(
                          color: Color(0x0A000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E3A24) : const Color(0xFFEBFEEB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/image/figma_freelance_marketer/wallet_direct_icon.svg',
                        width: 22,
                        height: 22,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'direct_earnings_title'.tr,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF4B5563),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.directRate.toStringAsFixed(2),
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white70 : _darkText,
                        ),
                      ),
                      const SizedBox(width: 2),
                      SarCurrencyWidget(size: 9, color: isDark ? Colors.white70 : _darkText),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          'fm_direct_rate_desc'.tr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 10,
                            color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        c.directEarnings.toStringAsFixed(
                            c.directEarnings.truncateToDouble() == c.directEarnings ? 0 : 2),
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _primaryGreen,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const SarCurrencyWidget(size: 16, color: _primaryGreen),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E3A24) : const Color(0xFFEBFEEB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${c.directCustomersCount} ${'customer'.tr}',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _primaryGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Team Earnings Card (Left in RTL)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF221A35) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF2C3240) : const Color(0x558B5CF6),
                ),
                boxShadow: isDark
                    ? null
                    : const [
                        BoxShadow(
                          color: Color(0x0A000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2E1F4D) : const Color(0xFFF3E8FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/image/figma_freelance_marketer/wallet_team_icon.svg',
                        width: 22,
                        height: 22,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'team_earnings_title'.tr,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF4B5563),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.teamRate.toStringAsFixed(2),
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white70 : _darkText,
                        ),
                      ),
                      const SizedBox(width: 2),
                      SarCurrencyWidget(size: 9, color: isDark ? Colors.white70 : _darkText),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          'fm_team_rate_desc'.tr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 10,
                            color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        c.teamEarnings.toStringAsFixed(
                            c.teamEarnings.truncateToDouble() == c.teamEarnings ? 0 : 2),
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF7C3AED),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const SarCurrencyWidget(size: 16, color: Color(0xFF7C3AED)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2E1F4D) : const Color(0xFFF3E8FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${c.teamCustomersCount} ${'customer'.tr}',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF7C3AED),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWithdrawalHistoryCard(
    BuildContext context,
    MarketerController c,
    bool isDark,
  ) {
    final items = c.withdrawals;

    return Container(
      key: const Key('marketer_withdrawal_history_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C2028) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF3F4F6),
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'withdrawal_history_title'.tr,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : _darkText,
                ),
              ),
              if (c.isLoadingWithdrawals)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _primaryGreen,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (c.withdrawalsError && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  Text(
                    'load_failed_retry'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: c.loadWithdrawals,
                    child: Text('retry'.tr),
                  ),
                ],
              ),
            )
          else if (!c.isLoadingWithdrawals && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  Icon(
                    IconlyLight.wallet,
                    size: 40,
                    color: isDark ? const Color(0xFF4B5563) : const Color(0xFFD1D5DB),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'no_withdrawals_yet'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, __) => Divider(
                height: 16,
                color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF3F4F6),
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                final id = item['id']?.toString() ?? '-';
                final status = (item['status'] ?? item['request_status'] ?? '').toString();
                final statusLabel = MarketerWithdrawalDetailsSheet.resolveStatusLabel(item);
                final badgeColor = MarketerWithdrawalDetailsSheet.statusColor(status);
                final amount = double.tryParse('${item['amount'] ?? 0}') ?? 0.0;
                final bankName = (item['bank_name'] ?? '').toString().trim();
                final maskedIban = MarketerWithdrawalDetailsSheet.maskIban(item['iban']?.toString());
                final rawDate = (item['requested_at'] ?? item['created_at'] ?? '').toString();
                final datePart = rawDate.contains('T')
                    ? rawDate.split('T').first
                    : (rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate);

                return InkWell(
                  key: Key('withdrawal_item_$id'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => MarketerWithdrawalDetailsSheet.show(context, item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            IconlyLight.wallet,
                            size: 20,
                            color: badgeColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '#$id${bankName.isNotEmpty ? ' • $bankName' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : _darkText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$maskedIban${datePart.isNotEmpty ? ' • $datePart' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 11,
                                  color: Color(0xFF9CA3AF),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  statusLabel,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: badgeColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              amount.toStringAsFixed(amount.truncateToDouble() == amount ? 0 : 2),
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : _darkText,
                              ),
                            ),
                            const SizedBox(width: 3),
                            SarCurrencyWidget(
                              size: 12,
                              color: isDark ? Colors.white : _darkText,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
