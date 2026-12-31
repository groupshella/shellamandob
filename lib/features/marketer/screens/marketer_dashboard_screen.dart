import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/core/widgets/skeleton_loading_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sixam_mart/features/auth/controllers/auth_controller.dart';
import 'package:sixam_mart/features/marketer/controllers/marketer_controller.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_commissions_screen.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_header.dart';
import 'package:sixam_mart/features/marketer/widgets/sar_currency_widget.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sixam_mart/features/employee/screens/employee_main_screen.dart';
import 'package:sixam_mart/features/employee/network/screens/add_driver_lead_screen.dart';
import 'package:sixam_mart/features/profile/controllers/profile_controller.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_bank_transfer_sheet.dart';
import 'package:sixam_mart/features/marketer/widgets/marketer_pending_balance_sheet.dart';
import 'package:sixam_mart/features/notification/controllers/notification_controller.dart';
import 'package:sixam_mart/helper/route_helper.dart';

class MarketerDashboardScreen extends StatefulWidget {
  final bool isRoot;
  const MarketerDashboardScreen({super.key, this.isRoot = false});

  @override
  State<MarketerDashboardScreen> createState() => _MarketerDashboardScreenState();
}

class _MarketerDashboardScreenState extends State<MarketerDashboardScreen>
    with WidgetsBindingObserver {
  static const Color _primaryGreen = Color(0xFF30913F);
  static const Color _darkText = Color(0xFF111B18);

  bool get isRoot => widget.isRoot;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshUnreadCount();
      if (Get.isRegistered<AuthController>() && Get.find<AuthController>().isLoggedIn()) {
        Get.find<AuthController>().updateToken();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshUnreadCount();
    }
  }

  Future<void> _refreshUnreadCount() async {
    if (!mounted || !Get.isRegistered<NotificationController>()) return;
    await Get.find<NotificationController>().getNotificationList(true);
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;

        return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121418) : Colors.white,
      bottomNavigationBar: (isRoot || !Get.find<MarketerController>().isGrowthSpecialist)
          ? null
          : Container(
        color: isDark ? const Color(0xFF1C2028) : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  Get.back();
                } else {
                  Get.offAll(() => const EmployeeMainScreen());
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'marketing_specialist_mode'.tr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (isRoot)
              _buildHomeHeader(context, isDark)
            else
              MarketerHeader(
                title: 'voucher_marketer'.tr,
                showBackButton: true,
              ),
            Expanded(
              child: GetBuilder<MarketerController>(
                builder: (c) {
                  if (c.isLoading && c.data == null) {
                    return SkeletonLoadingWidgets.employeeHomeSkeleton(isDark: isDark);
                  }
                  return RefreshIndicator(
                    color: _primaryGreen,
                    onRefresh: () async {
                      await Future.wait([
                        c.loadDashboard(),
                        _refreshUnreadCount(),
                      ]);
                    },
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(16, 10, 16, isRoot ? 108 : 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!isRoot) ...[
                            // 1. Hero Gradient Balance Card
                            _buildHeroBalanceCard(context, c, isDark),
                            const SizedBox(height: 16),
                          ],

                          // 2. Personal QR Code Card (Figma 10055:48695)
                          _buildQRCard(context, c, isDark),
                          const SizedBox(height: 16),

                          // 3. Add Driver Banner Card (Figma 10055:48711)
                          _buildAddDriverCard(context, isDark),
                          const SizedBox(height: 16),

                          // 4. KPI Cards (Figma 10055:48718 & 10055:48726)
                          _buildKPICards(c, isDark),
                          const SizedBox(height: 16),

                          if (!isRoot) ...[
                            // 5. Recent Commissions Card
                            _buildRecentCommissionsCard(c, isDark),
                            const SizedBox(height: 24),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
      },
    );
  }

  Widget _buildHomeHeader(BuildContext context, bool isDark) {
    return GetBuilder<ProfileController>(
      builder: (profileController) {
        final user = profileController.userInfoModel;
        final name = user != null
            ? '${user.fName ?? ''} ${user.lName ?? ''}'.trim()
            : '';

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          color: isDark ? const Color(0xFF121418) : Colors.white,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name.isNotEmpty
                          ? '${'welcome_greeting'.tr} $name'
                          : 'voucher_marketer'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        color: isDark ? Colors.white : _darkText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ready_to_start_day'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        color: isDark
                            ? const Color(0xFF9CA3AF)
                            : const Color(0xFF555555),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildNotificationBell(context, isDark),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNotificationBell(BuildContext context, bool isDark) {
    if (!Get.isRegistered<NotificationController>()) {
      return IconButton(
        key: const Key('marketer_notification_bell'),
        onPressed: () => Get.toNamed<void>(RouteHelper.getNotificationRoute()),
        icon: Icon(
          IconlyLight.notification,
          size: 24,
          color: isDark ? Colors.white : _darkText,
        ),
      );
    }

    final notifCtrl = Get.find<NotificationController>();
    return Obx(() {
      final count = notifCtrl.unreadCount.value;
      final badgeLabel = count > 99 ? '99+' : '$count';

      return Material(
        color: isDark ? const Color(0xFF1C2028) : const Color(0xFFF6F5F8),
        shape: const CircleBorder(),
        child: InkWell(
          key: const Key('marketer_notification_bell'),
          customBorder: const CircleBorder(),
          onTap: () {
            Get.toNamed<void>(RouteHelper.getNotificationRoute())
                ?.then((_) => _refreshUnreadCount());
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  IconlyLight.notification,
                  size: 22,
                  color: isDark ? Colors.white : _darkText,
                ),
                if (count > 0)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      key: const Key('marketer_notification_badge'),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE53935),
                        shape: BoxShape.rectangle,
                        borderRadius: BorderRadius.all(Radius.circular(10)),
                      ),
                      child: Center(
                        child: Text(
                          badgeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildAddDriverCard(BuildContext context, bool isDark) {
    // Figma 10055:48711 — Clean white card with subtle shadow, 38px circular green icon, single title "إضافة سائق".
    return GestureDetector(
      onTap: () => Get.to(() => const AddDriverLeadScreen()),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1C2028) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF6F5F8),
            width: 1,
          ),
          boxShadow: isDark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    offset: Offset(0, 7),
                    blurRadius: 9.9,
                  ),
                ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E3A24) : const Color(0xFFEBFEEB),
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(8),
              child: SvgPicture.asset(
                'assets/image/figma_freelance_marketer/truck_driver.svg',
                colorFilter: const ColorFilter.mode(_primaryGreen, BlendMode.srcIn),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'fm_add_driver'.tr,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF1A1A2E),
                ),
              ),
            ),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? IconlyLight.arrowLeft2
                  : IconlyLight.arrowRight2,
              size: 20,
              color: isDark ? Colors.white70 : _darkText,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------- 1. Hero Balance Card (Figma Exact)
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
                    width: 0.80, color: isDark ? const Color(0xFF2C3240) : Colors.white),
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
                      SarCurrencyWidget(
                          size: 28, color: isDark ? Colors.white : _darkText),
                      const SizedBox(width: 8),
                      Text(
                        c.balance.toStringAsFixed(
                            c.balance.truncateToDouble() == c.balance ? 0 : 2),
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

          // 3 Mini Cards Row (In RTL: Bank Transfer Right, Pending Middle, Today's Left)
          Row(
            children: [
              // Card 1: Bank Transfer (Right)
              Expanded(
                child: GestureDetector(
                  onTap: () => MarketerBankTransferSheet.show(context),
                  child: Container(
                    height: 80,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      color: _primaryGreen,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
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
                          maxLines: 2,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Card 2: Pending Balance (Middle)
              Expanded(
                child: GestureDetector(
                  onTap: () => MarketerPendingBalanceSheet.show(context),
                  child: Container(
                    height: 80,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      color: isDark ? const Color(0xFF1C2028) : const Color(0xFFF6F5F8),
                      shape: RoundedRectangleBorder(
                        side: BorderSide(
                            width: 1,
                            color: isDark ? const Color(0xFF2C3240) : const Color(0x1E555555)),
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
                            SarCurrencyWidget(
                                size: 13, color: isDark ? Colors.white : _darkText),
                            const SizedBox(width: 4),
                            Text(
                              c.pendingBalance.toStringAsFixed(0),
                              style: TextStyle(
                                color: isDark ? Colors.white : _darkText,
                                fontSize: 18,
                                fontFamily: 'Tajawal',
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.pendingBalance > 0
                              ? '${'remaining_days'.tr} ${c.pendingDays} ${'days'.tr}'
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

              // Card 3: Today's Customers (Left)
              Expanded(
                child: Container(
                  height: 80,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  clipBehavior: Clip.antiAlias,
                  decoration: ShapeDecoration(
                    color: isDark ? const Color(0xFF1C2028) : const Color(0xFFF6F5F8),
                    shape: RoundedRectangleBorder(
                      side: BorderSide(
                          width: 1,
                          color: isDark ? const Color(0xFF2C3240) : const Color(0x1E555555)),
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
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------- 2. Personal QR Card (Figma Exact)
  Widget _buildQRCard(BuildContext context, MarketerController c, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: ShapeDecoration(
        color: isDark ? const Color(0xFF1C2028) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: isDark ? const BorderSide(color: Color(0xFF2C3240)) : BorderSide.none,
        ),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'personal_qr_code'.tr,
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF1A1A2E),
              fontSize: 15,
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'let_others_scan_and_join'.tr,
            style: TextStyle(
              color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
              fontSize: 12,
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 16),

          // Large QR Code with Styled Container
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: ShapeDecoration(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  side: const BorderSide(width: 1.60, color: Color(0xFFE5E7EB)),
                  borderRadius: BorderRadius.circular(16),
                ),
                shadows: const [
                  BoxShadow(
                    color: Color(0x190AB564),
                    blurRadius: 20,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: QrImageView(
                data: c.qrLink,
                version: QrVersions.auto,
                size: 150,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF111B18),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF111B18),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Code & Social Action Bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: ShapeDecoration(
              color: isDark ? const Color(0xFF252B37) : const Color(0xFFF0F4F8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Code Text (Right in RTL — matches Figma 10055:48709)
                Text(
                  c.code,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF1A1A2E),
                    fontSize: 14,
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),

                // Quick Share Buttons (Left in RTL — Copy, WhatsApp, Telegram, Messenger)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Copy Button — light green rounded square
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: c.code));
                        Get.snackbar(
                          'success'.tr,
                          'code_copied_success'.tr,
                          backgroundColor: _primaryGreen,
                          colorText: Colors.white,
                          duration: const Duration(seconds: 2),
                        );
                      },
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: ShapeDecoration(
                          color: const Color(0xFFEBFEEB),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Center(
                          child: SvgPicture.string(
                            '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="none">
                              <rect x="7" y="7" width="9" height="10" rx="1.5" stroke="#30913F" stroke-width="1.5"/>
                              <path d="M13 7V5.5A1.5 1.5 0 0011.5 4h-7A1.5 1.5 0 003 5.5v8A1.5 1.5 0 004.5 15H7" stroke="#30913F" stroke-width="1.5"/>
                            </svg>''',
                            width: 16,
                            height: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // WhatsApp — exact Figma green circle
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri.parse(
                            'https://wa.me/?text=${Uri.encodeComponent(c.shareText)}');
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri,
                              mode: LaunchMode.externalApplication);
                        } else {
                          Share.share(c.shareText);
                        }
                      },
                      child: SvgPicture.string(
                        '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
                          <circle cx="16" cy="16" r="16" fill="#25D366"/>
                          <path d="M22.5 9.5A9.48 9.48 0 0016 7a9.5 9.5 0 00-8.232 14.233L7 25l3.867-.74A9.5 9.5 0 0022.5 9.5zM16 24.1a7.9 7.9 0 01-4.027-1.103l-.29-.172-2.294.44.447-2.237-.19-.298A7.9 7.9 0 1116 24.1zm4.33-5.917c-.237-.119-1.4-.69-1.617-.768-.217-.08-.374-.119-.532.119-.158.237-.61.768-.748.926-.137.158-.275.178-.513.059-.237-.119-1.002-.37-1.907-1.178-.705-.63-1.181-1.408-1.319-1.646-.138-.237-.015-.365.104-.483.107-.106.237-.276.356-.415.119-.138.158-.237.237-.394.08-.158.04-.296-.02-.415-.059-.119-.532-1.282-.729-1.755-.192-.46-.387-.398-.532-.405l-.453-.008a.87.87 0 00-.63.296c-.217.237-.828.81-.828 1.973 0 1.163.848 2.286.966 2.444.119.158 1.668 2.548 4.042 3.573.565.244 1.005.39 1.349.498.567.18 1.083.155 1.491.094.455-.068 1.4-.572 1.597-1.124.197-.552.197-1.025.138-1.124-.059-.098-.217-.158-.453-.276z" fill="white"/>
                        </svg>''',
                        width: 24,
                        height: 24,
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Telegram — exact Figma blue circle
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri.parse(
                            'https://t.me/share/url?url=${Uri.encodeComponent(c.qrLink)}&text=${Uri.encodeComponent(c.shareText)}');
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri,
                              mode: LaunchMode.externalApplication);
                        } else {
                          Share.share(c.shareText);
                        }
                      },
                      child: SvgPicture.string(
                        '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
                          <circle cx="16" cy="16" r="16" fill="#29B6F6"/>
                          <path d="M22.93 10.25l-2.654 12.52c-.2.886-.72 1.107-1.46.688l-4.03-2.97-1.947 1.875c-.215.215-.395.395-.81.395l.29-4.106 7.47-6.746c.325-.29-.07-.45-.505-.16l-9.232 5.81-3.976-1.242c-.864-.27-.882-.864.18-1.28l15.53-5.986c.72-.26 1.348.16 1.144 1.202z" fill="white"/>
                        </svg>''',
                        width: 24,
                        height: 24,
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Messenger — exact Figma gradient circle
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri.parse(
                            'fb-messenger://share?link=${Uri.encodeComponent(c.qrLink)}');
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri,
                              mode: LaunchMode.externalApplication);
                        } else {
                          Share.share(c.shareText);
                        }
                      },
                      child: SvgPicture.string(
                        '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
                          <defs>
                            <linearGradient id="mg" x1="50%" y1="100%" x2="50%" y2="0%">
                              <stop offset="0%" stop-color="#E01AFF"/>
                              <stop offset="50%" stop-color="#0078FF"/>
                              <stop offset="100%" stop-color="#00D3FF"/>
                            </linearGradient>
                          </defs>
                          <circle cx="16" cy="16" r="16" fill="url(#mg)"/>
                          <path d="M16 7C10.925 7 7 10.69 7 15.272c0 2.747 1.37 5.196 3.516 6.817V25l3.207-1.762a9.37 9.37 0 002.277.279c5.075 0 9-3.69 9-8.272C25 10.69 21.075 7 16 7zm.892 11.127l-2.294-2.44-4.474 2.44 4.924-5.23 2.35 2.44 4.418-2.44-4.924 5.23z" fill="white"/>
                        </svg>''',
                        width: 24,
                        height: 24,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------- 3. KPI Cards (Figma 9632:35055 & 9632:35069 Exact)
  Widget _buildKPICards(MarketerController c, bool isDark) {
    return Column(
      children: [
        // KPI Card 1: العملاء المكتسبون بنجاح (Full Width - Figma 9632:35055)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20.8, vertical: 10),
          decoration: ShapeDecoration(
            color: isDark ? const Color(0xFF162A1D) : const Color(0xFFFAFFFA),
            shape: RoundedRectangleBorder(
              side: BorderSide(
                width: 0.80,
                color: isDark ? const Color(0xFF2C3240) : const Color(0x7030913F),
              ),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: ShapeDecoration(
                      color: _primaryGreen,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(32),
                      ),
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/image/figma_kpi_profile_tick.svg',
                        width: 20,
                        height: 20,
                      ),
                    ),
                  ),
                  _buildGrowthBadge('${c.kpiGrowthPct}%', isDark),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'successfully_acquired_customers'.tr,
                style: TextStyle(
                  color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6A7282),
                  fontSize: 16,
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${c.payingCustomers} ${'customers_acc_unit'.tr}',
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF1E2939),
                  fontSize: 24,
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Row with 3 Bottom KPI Cards — exact Figma 9632:35069
        // In RTL order (Right to Left):
        // 1. العملاء المترددون (9632:35115)
        // 2. انضمام مسوقين (9632:35096)
        // 3. إجمالي عمليات مسح الـ QR (9632:35070)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Card 1 (Right in RTL): العملاء المترددون (9632:35115)
              Expanded(
                child: _buildSmallKpiCard(
                  isDark: isDark,
                  bgColor: isDark ? const Color(0xFF1C2028) : const Color(0xFFFCFCFD),
                  iconCircleColor: isDark ? const Color(0xFF374151) : const Color(0xFFC6C8CE),
                  iconAsset: 'assets/image/figma_kpi_profile_delete.svg',
                  badgeText: '${c.kpiGrowthPct}%',
                  isDownBadge: true,
                  label: 'hesitant_customers_label'.tr,
                  value: '${c.hesitantCustomers} ${'customers_acc_unit'.tr}',
                ),
              ),
              const SizedBox(width: 8),

              // Card 2 (Middle in RTL): انضمام مسوقين (9632:35096)
              Expanded(
                child: _buildSmallKpiCard(
                  isDark: isDark,
                  bgColor: isDark ? const Color(0xFF1C2028) : Colors.white,
                  iconCircleColor: _primaryGreen,
                  iconAsset: 'assets/image/figma_kpi_user_tag.svg',
                  badgeText: '${c.kpiGrowthPct}%',
                  isDownBadge: false,
                  label: 'marketers_joined_label'.tr,
                  value: '${c.joinedMarketersCount} ${'customers_acc_unit'.tr}',
                ),
              ),
              const SizedBox(width: 8),

              // Card 3 (Left in RTL): إجمالي عمليات مسح الـ QR (9632:35070)
              Expanded(
                child: _buildSmallKpiCard(
                  isDark: isDark,
                  bgColor: isDark ? const Color(0xFF1C2028) : Colors.white,
                  iconCircleColor: _primaryGreen,
                  iconAsset: 'assets/image/figma_kpi_qr_scan.svg',
                  badgeText: '${c.kpiGrowthPct}%',
                  isDownBadge: false,
                  label: 'total_qr_scans_label'.tr,
                  value: '${c.totalScans} ${'customers_acc_unit'.tr}',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSmallKpiCard({
    required bool isDark,
    required Color bgColor,
    required Color iconCircleColor,
    required String iconAsset,
    required String badgeText,
    required bool isDownBadge,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(8.8),
      decoration: ShapeDecoration(
        color: bgColor,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            width: 0.80,
            color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF3F4F6),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: ShapeDecoration(
                  color: iconCircleColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(32),
                  ),
                ),
                child: Center(
                  child: SvgPicture.asset(
                    iconAsset,
                    width: 16,
                    height: 16,
                  ),
                ),
              ),
              isDownBadge
                  ? _buildDownBadge(badgeText, isDark)
                  : _buildGrowthBadge(badgeText, isDark),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6A7282),
              fontSize: 12,
              height: 1.2,
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF1E2939),
              fontSize: 16,
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrowthBadge(String value, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: ShapeDecoration(
        color: isDark ? const Color(0xFF1E3A24) : const Color(0xFFF0FDF4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF008236),
              fontSize: 12,
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 2),
          SvgPicture.asset(
            'assets/image/figma_kpi_arrow_up_green.svg',
            width: 12,
            height: 12,
          ),
        ],
      ),
    );
  }

  Widget _buildDownBadge(String value, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: ShapeDecoration(
        color: isDark ? const Color(0xFF252B37) : const Color(0xFFF0F0F1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF555555),
              fontSize: 12,
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 2),
          Transform.flip(
            flipY: true,
            child: SvgPicture.asset(
              'assets/image/figma_kpi_arrow_down_grey.svg',
              width: 12,
              height: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------- 4. Recent Commissions Card (Figma Exact)
  Widget _buildRecentCommissionsCard(MarketerController c, bool isDark) {
    final txns = c.transactions;
    final recent = txns.take(4).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(
        color: isDark ? const Color(0xFF1C2028) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: isDark ? const BorderSide(color: Color(0xFF2C3240)) : BorderSide.none,
        ),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'recent_commissions'.tr,
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF1A1A2E),
                  fontSize: 14,
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w700,
                ),
              ),
              GestureDetector(
                onTap: () => Get.to(() => const MarketerCommissionsScreen()),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: ShapeDecoration(
                    color: isDark ? const Color(0xFF252B37) : const Color(0xFFF6F5F8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(
                    'view_all'.tr,
                    style: const TextStyle(
                      color: _primaryGreen,
                      fontSize: 12,
                      fontFamily: 'Tajawal',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'no_commissions_yet'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF98A2B3),
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recent.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 14, color: isDark ? const Color(0xFF2C3240) : const Color(0xFFF3F4F6)),
              itemBuilder: (context, i) {
                final t = recent[i];
                final isPending = (t['status'] ?? '').toString() == 'pending' ||
                    (t['status'] ?? '').toString() == 'معلّقة';
                final amount = t['reward'] ?? t['amount'] ?? 1;

                return Row(
                  children: [
                    // Coin Icon Box (Figma 9632:35149: 40x40 with rounded 12)
                    Container(
                      width: 40,
                      height: 40,
                      decoration: ShapeDecoration(
                        color: isPending
                            ? (isDark ? const Color(0xFF332512) : const Color(0xFFFEF3DC))
                            : (isDark ? const Color(0xFF1E3A24) : const Color(0xFFE6F9F0)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Center(
                        child: SvgPicture.asset(
                          isPending
                              ? 'assets/image/figma_comm_coin_amber.svg'
                              : 'assets/image/figma_comm_coin_green.svg',
                          width: 21.3,
                          height: 21.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Texts
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (t['title'] ?? 'new_client_join_commission'.tr)
                                .toString(),
                            style: TextStyle(
                              color: isDark ? Colors.white : const Color(0xFF1A1A2E),
                              fontSize: 13,
                              fontFamily: 'Tajawal',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            (t['time'] ?? t['date'] ?? 'today_sample_time'.tr)
                                .toString(),
                            style: TextStyle(
                              color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                              fontSize: 11,
                              fontFamily: 'Tajawal',
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isPending
                                ? 'pending_days_remaining_sample'.tr
                                : 'registered_successfully'.tr,
                            style: TextStyle(
                              color: isPending
                                  ? const Color(0xFFEC9C18)
                                  : _primaryGreen,
                              fontSize: 11,
                              fontFamily: 'Tajawal',
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Amount with SAR currency SVG (Figma 9632:35137)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '+$amount',
                          style: TextStyle(
                            color: isPending
                                ? const Color(0xFFEC9C18)
                                : _primaryGreen,
                            fontSize: 15,
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 4),
                        SvgPicture.asset(
                          isPending
                              ? 'assets/image/figma_comm_sar_amber.svg'
                              : 'assets/image/figma_comm_sar_green.svg',
                          width: 12,
                          height: 15,
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
