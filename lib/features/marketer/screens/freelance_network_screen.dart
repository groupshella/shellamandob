import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/core/widgets/skeleton_loading_widgets.dart';
import 'package:sixam_mart/features/employee/network/controllers/my_network_controller.dart';
import 'package:sixam_mart/features/employee/network/models/network_models.dart';
import 'package:sixam_mart/features/employee/network/screens/marketers_list_screen.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_drivers_list_screen.dart';
import 'package:sixam_mart/features/marketer/screens/marketer_driver_profile_screen.dart';
import 'package:sixam_mart/features/employee/network/screens/add_driver_lead_screen.dart';
import 'package:sixam_mart/features/marketer/widgets/sar_currency_widget.dart';
import 'package:url_launcher/url_launcher.dart';

class FreelanceNetworkScreen extends StatefulWidget {
  final bool isRoot;
  const FreelanceNetworkScreen({super.key, this.isRoot = false});

  @override
  State<FreelanceNetworkScreen> createState() => _FreelanceNetworkScreenState();
}

class _FreelanceNetworkScreenState extends State<FreelanceNetworkScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);
  static const Color _darkText = Color(0xFF111B18);

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<MyNetworkController>()) {
      Get.find<MyNetworkController>().fetchNetworkData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Get.find<ThemeController>().darkTheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final pageBg = isDark ? const Color(0xFF121418) : const Color(0xFFF9FAFB);
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final textDark = isDark ? Colors.white : _darkText;
    final textSub = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final borderColor = isDark ? const Color(0xFF2C3240) : const Color(0xFFE5E7EB);

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: !widget.isRoot,
        leading: widget.isRoot
            ? null
            : IconButton(
                onPressed: () => Get.back(),
                icon: Icon(
                  isRtl ? IconlyLight.arrowRight2 : IconlyLight.arrowLeft2,
                  color: textDark,
                ),
              ),
        title: Text(
          'my_network'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
      ),
      body: SafeArea(
        child: GetBuilder<MyNetworkController>(
          builder: (c) {
            if (c.isLoadingOverview && c.overview == null) {
              return SkeletonLoadingWidgets.vacationsSkeleton(isDark: isDark);
            }
            final overview = c.overview;

            return RefreshIndicator(
              color: _primaryGreen,
              onRefresh: c.fetchNetworkData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Top 3 Decorative Stat Cards (Figma 10055:45556)
                    _buildTopThreeCards(overview, isDark, cardBg, textDark, textSub),
                    const SizedBox(height: 14),

                    // 2. Ring Progress Cards (Active Marketers & Today Customers)
                    _buildRingCards(overview, isDark, cardBg, textDark, textSub),
                    const SizedBox(height: 14),

                    // 3. Marketers Needing Follow-up Section
                    _buildNeedsFollowUpSection(c, overview, isDark, cardBg, textDark, textSub, borderColor),
                    const SizedBox(height: 14),

                    // 4. Added Drivers Section (Figma 10055:45556)
                    _buildAddedDriversSection(overview, isDark, cardBg, textDark, textSub, borderColor),
                    SizedBox(height: widget.isRoot ? 90 : 24),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------- 1. Top 3 Decorative Stat Cards (Figma 10055:45565 — exact 127px + wavy blob SVGs)
  Widget _buildTopThreeCards(
    NetworkOverviewModel? overview,
    bool isDark,
    Color cardBg,
    Color textDark,
    Color textSub,
  ) {
    final growthCount = overview?.growthSpecialistsCount ?? 0;
    final marketerCount = overview?.freelanceMarketersCount ?? (overview?.totalSubMarketers ?? 0);
    final driverCount = overview?.driversCount ?? (overview?.addedDrivers.length ?? 0);

    return Row(
      children: [
        // Card 1: أخصائي تسويق (Right in RTL — #D1FDEF + teal wavy blobs)
        Expanded(
          child: _buildBlobStatCard(
            title: 'growth_specialist_badge'.tr,
            count: '$growthCount',
            bgColor: isDark ? const Color(0xFF133A32) : const Color(0xFFD1FDEF),
            blobAsset: 'assets/image/figma_freelance_marketer/net_blob_teal.svg',
            textColor: isDark ? Colors.white : _darkText,
            isDark: isDark,
            onTap: () => Get.to(() => const MarketersListScreen()),
          ),
        ),
        const SizedBox(width: 8),

        // Card 2: مسوق (Middle in RTL — #EBFEEB + green wavy blobs)
        Expanded(
          child: _buildBlobStatCard(
            title: 'fm_marketer_short'.tr,
            count: '$marketerCount',
            bgColor: isDark ? const Color(0xFF16351F) : const Color(0xFFEBFEEB),
            blobAsset: 'assets/image/figma_freelance_marketer/net_blob_green.svg',
            textColor: isDark ? Colors.white : _darkText,
            isDark: isDark,
            onTap: () => Get.to(() => const MarketersListScreen()),
          ),
        ),
        const SizedBox(width: 8),

        // Card 3: السائقين (Left in RTL — #EFE6FF + purple wavy blobs)
        Expanded(
          child: _buildBlobStatCard(
            title: 'drivers_label'.tr,
            count: '$driverCount',
            bgColor: isDark ? const Color(0xFF281D42) : const Color(0xFFEFE6FF),
            blobAsset: 'assets/image/figma_freelance_marketer/net_blob_purple.svg',
            textColor: isDark ? Colors.white : _darkText,
            isDark: isDark,
            onTap: () => Get.to(() => const MarketerDriversListScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildBlobStatCard({
    required String title,
    required String count,
    required Color bgColor,
    required String blobAsset,
    required Color textColor,
    required bool isDark,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 127,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isDark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x08000000),
                    offset: Offset(0, 4),
                    blurRadius: 8.9,
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            children: [
              // Bottom-right organic blob (Figma 75.34deg)
              Positioned(
                left: 14,
                top: 72,
                child: Opacity(
                  opacity: isDark ? 0.25 : 1.0,
                  child: Transform.rotate(
                    angle: 75.34 * math.pi / 180,
                    child: SvgPicture.asset(blobAsset, width: 88, height: 106),
                  ),
                ),
              ),
              // Top-left organic blob (Figma -118deg)
              Positioned(
                left: -58,
                top: -62,
                child: Opacity(
                  opacity: isDark ? 0.25 : 1.0,
                  child: Transform.rotate(
                    angle: -118 * math.pi / 180,
                    child: SvgPicture.asset(blobAsset, width: 88, height: 106),
                  ),
                ),
              ),
              // Bottom-left small organic blob
              Positioned(
                left: -18,
                top: 84,
                child: Opacity(
                  opacity: isDark ? 0.25 : 1.0,
                  child: Transform.rotate(
                    angle: -174 * math.pi / 180,
                    child: SvgPicture.asset(blobAsset, width: 38, height: 45),
                  ),
                ),
              ),
              // Top-right small organic blob
              Positioned(
                right: -14,
                top: -14,
                child: Opacity(
                  opacity: isDark ? 0.25 : 1.0,
                  child: Transform.rotate(
                    angle: -15 * math.pi / 180,
                    child: SvgPicture.asset(blobAsset, width: 38, height: 45),
                  ),
                ),
              ),
              // Centered Title + Count
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        count,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------- 2. Full-Width Stacked Ring Cards (Figma 10055:45590 & 45598)
  Widget _buildRingCards(
    NetworkOverviewModel? overview,
    bool isDark,
    Color cardBg,
    Color textDark,
    Color textSub,
  ) {
    final active = overview?.activeMarketersCount ?? 0;
    final total = overview?.totalSubMarketers ?? 0;
    final activePct = total > 0 ? (active / total).clamp(0.0, 1.0) : 0.0;
    final todayCust = overview?.todayNetworkCustomers ?? 0;

    return Column(
      children: [
        // Card 1: المسوقون النشطون (Figma 10055:45590 — height 68, radius 8)
        Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF2C3240) : const Color(0x66C6C8CE),
            ),
            boxShadow: isDark
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 9.9,
                      offset: Offset(0, 7),
                    ),
                  ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'active_marketers_stat'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'fm_active_marketers_subtitle'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        color: isDark ? textSub : const Color(0xFF555555),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 50,
                height: 50,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: activePct,
                      strokeWidth: 4,
                      backgroundColor: isDark ? const Color(0xFF2C3240) : const Color(0xFFE5E7EB),
                      valueColor: const AlwaysStoppedAnimation<Color>(_primaryGreen),
                    ),
                    Center(
                      child: Text(
                        '$active',
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Card 2: عملاء اليوم (Figma 10055:45598 — height 68, radius 8)
        Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? const Color(0xFF2C3240) : const Color(0x66C6C8CE),
            ),
            boxShadow: isDark
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 9.9,
                      offset: Offset(0, 7),
                    ),
                  ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'today_customers'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'fm_today_customers_subtitle'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        color: isDark ? textSub : const Color(0xFF555555),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF2E1F4D) : const Color(0xFFEFE6FF),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '$todayCust',
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : _darkText,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------- 3. Marketers Needing Follow-up Section
  Widget _buildNeedsFollowUpSection(
    MyNetworkController controller,
    NetworkOverviewModel? overview,
    bool isDark,
    Color cardBg,
    Color textDark,
    Color textSub,
    Color borderColor,
  ) {
    final idleMarketers = overview?.idleMarketers ?? [];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: isDark ? Border.all(color: borderColor) : null,
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0F000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'marketers_needing_followup'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'fm_idle_subtitle'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        color: isDark ? textSub : const Color(0xFF555555),
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => Get.to(() => const MarketersListScreen()),
                child: Text(
                  'view_all'.tr,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: _primaryGreen,
                    decoration: TextDecoration.underline,
                    decorationColor: _primaryGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (idleMarketers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'all_marketers_active_good'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    color: textSub,
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: idleMarketers.length > 3 ? 3 : idleMarketers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final m = idleMarketers[index];
                return Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF252B37) : const Color(0xFFF3F4F6),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          m.name.isNotEmpty ? m.name[0] : 'M',
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.name,
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${'last_referrals'.tr}: ${m.customersCount}',
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 11,
                              color: textSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (m.phone != null && m.phone!.isNotEmpty)
                      IconButton(
                        onPressed: () async {
                          final uri = Uri.parse('https://wa.me/${m.phone}');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        },
                        icon: const Icon(IconlyLight.chat, size: 20, color: _primaryGreen),
                      ),
                  ],
                );
              },
            ),

          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: () => Get.to(() => const MarketersListScreen()),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                'view_all_marketers'.tr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------- 4. Added Drivers Section (Figma 10055:45556)
  Widget _buildAddedDriversSection(
    NetworkOverviewModel? overview,
    bool isDark,
    Color cardBg,
    Color textDark,
    Color textSub,
    Color borderColor,
  ) {
    final drivers = overview?.addedDrivers ?? [];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'drivers_added_by_you'.tr,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
              TextButton(
                onPressed: () => Get.to(() => const MarketerDriversListScreen()),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
                child: Text(
                  'view_all'.tr,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _primaryGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (drivers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    Text(
                      'no_drivers_added_yet'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: textSub,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => Get.to(() => const AddDriverLeadScreen()),
                      icon: const Icon(IconlyLight.plus, size: 16, color: _primaryGreen),
                      label: Text(
                        'add_driver_btn'.tr,
                        style: const TextStyle(fontFamily: 'Tajawal', fontSize: 13, color: _primaryGreen),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: drivers.length > 3 ? 3 : drivers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final d = drivers[index];
                return GestureDetector(
                  onTap: () => Get.to(() => MarketerDriverProfileScreen(driverId: d.id, driverName: d.name)),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF252B37) : const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF261B3D) : const Color(0xFFEFE6FF),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(IconlyBold.user2, color: Color(0xFF8B5CF6), size: 20),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.name,
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: textDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${d.customersCount} ${'customer'.tr} • ${d.joinedAtText ?? ''}',
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 11,
                                  color: textSub,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              d.returnAmount.toStringAsFixed(2),
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(width: 2),
                            SarCurrencyWidget(size: 10, color: textDark),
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
