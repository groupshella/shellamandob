import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/core/widgets/skeleton_loading_widgets.dart';
import 'package:sixam_mart/features/marketer/widgets/sar_currency_widget.dart';
import 'package:sixam_mart/util/app_constants.dart';

/// Driver Profile & Customer Registrations Log matching Figma 10055:43744 ("ملف السائق").
class MarketerDriverProfileScreen extends StatefulWidget {
  final int driverId;
  final String? driverName;

  const MarketerDriverProfileScreen({
    super.key,
    required this.driverId,
    this.driverName,
  });

  @override
  State<MarketerDriverProfileScreen> createState() => _MarketerDriverProfileScreenState();
}

class _MarketerDriverProfileScreenState extends State<MarketerDriverProfileScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);
  static const Color _returnPurple = Color(0xFF6B53A8);
  static const Color _darkText = Color(0xFF111B18);

  bool _isLoading = true;
  Map<String, dynamic>? _driverData;
  List<Map<String, dynamic>> _registrations = [];

  @override
  void initState() {
    super.initState();
    _fetchDriverDetails();
  }

  Future<void> _fetchDriverDetails() async {
    setState(() => _isLoading = true);
    try {
      final res = await Get.find<ApiClient>().getData(
        '${AppConstants.marketerDriverLeadsUri}/${widget.driverId}',
        handleError: false,
      );
      if (res.statusCode == 200 && res.body is Map && res.body['data'] is Map) {
        final d = Map<String, dynamic>.from(res.body['data'] as Map);
        if (mounted) {
          setState(() {
            // Backend returns flat driver metrics inside `data`, or nested under `data['driver']`.
            _driverData = d['driver'] is Map
                ? Map<String, dynamic>.from(d['driver'] as Map)
                : d;
            _registrations = (d['registrations'] as List? ?? [])
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          });
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Get.find<ThemeController>().darkTheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final pageBg = isDark ? const Color(0xFF121418) : const Color(0xFFFCFCFD);
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final statTileBg = isDark ? const Color(0xFF252B37) : const Color(0xFFF6F5F8);
    final textDark = isDark ? Colors.white : _darkText;
    final textSub = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF7B8794);
    final borderColor = isDark ? const Color(0xFF2C3240) : const Color(0xFFECEEF2);

    final name = (_driverData?['name'] ?? widget.driverName ?? 'driver_label'.tr).toString().trim();
    final initial = name.isNotEmpty ? name.characters.first : 'س';
    final joinedAt = (_driverData?['joined_at_text'] ?? '').toString().trim();
    final customersCount = (_driverData?['customers_count'] as num?)?.toInt() ?? 0;
    final returnAmount = (_driverData?['return_amount'] as num?)?.toDouble() ?? 0.0;

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Transform(
            alignment: Alignment.center,
            transform: isRtl ? Matrix4.identity() : Matrix4.rotationY(math.pi),
            child: SvgPicture.asset(
              'assets/image/figma_activation_arrow_right.svg',
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(textDark, BlendMode.srcIn),
            ),
          ),
          onPressed: () => Get.back(),
        ),
        title: Text(
          'driver_profile_title'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
      ),
      body: _isLoading
          ? SkeletonLoadingWidgets.vacationsSkeleton(isDark: isDark)
          : RefreshIndicator(
              color: _primaryGreen,
              onRefresh: _fetchDriverDetails,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Unified Driver Hero + Dual Stats Card (Figma 10055:43744)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderColor, width: 0.8),
                        boxShadow: isDark
                            ? null
                            : const [
                                BoxShadow(
                                  color: Color(0x0D000000),
                                  blurRadius: 16,
                                  offset: Offset(0, 4),
                                ),
                              ],
                      ),
                      child: Column(
                        children: [
                          // Top row: initial rounded square + name + joined date
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF143326) : const Color(0xFFE6F9F0),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  initial,
                                  style: const TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: _primaryGreen,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: textDark,
                                      ),
                                    ),
                                    if (joinedAt.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        '${'joined_date_label'.tr}: $joinedAt',
                                        style: TextStyle(
                                          fontFamily: 'Tajawal',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: textSub,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Inner dual stat boxes
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                  decoration: BoxDecoration(
                                    color: statTileBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        '$customersCount',
                                        style: const TextStyle(
                                          fontFamily: 'Tajawal',
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          color: _primaryGreen,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'registered_customers_count'.tr,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: 'Tajawal',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: textSub,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                  decoration: BoxDecoration(
                                    color: statTileBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    children: [
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            SarCurrencyWidget(
                                              size: 16,
                                              color: isDark ? const Color(0xFFB39DDB) : _returnPurple,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              returnAmount.toStringAsFixed(2),
                                              style: TextStyle(
                                                fontFamily: 'Tajawal',
                                                fontSize: 22,
                                                fontWeight: FontWeight.w800,
                                                color: isDark ? const Color(0xFFB39DDB) : _returnPurple,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'total_driver_return'.tr,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: 'Tajawal',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: textSub,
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
                    ),
                    const SizedBox(height: 20),

                    // 2. Registrations Log Title ("سجل التسجيلات")
                    Text(
                      'registrations_log_title'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 10),

                    if (_registrations.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 0.8),
                        ),
                        child: Column(
                          children: [
                            Icon(IconlyLight.user2, size: 40, color: textSub.withValues(alpha: 0.5)),
                            const SizedBox(height: 8),
                            Text(
                              'no_driver_registrations_yet'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13,
                                color: textSub,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      // Unified white card with subtle dividers matching Figma 10055:43744
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 0.8),
                          boxShadow: isDark
                              ? null
                              : const [
                                  BoxShadow(
                                    color: Color(0x08000000),
                                    blurRadius: 12,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _registrations.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            thickness: 0.8,
                            color: borderColor,
                          ),
                          itemBuilder: (context, index) {
                            final item = _registrations[index];
                            final idxNum = (item['index'] as num?)?.toInt() ?? (index + 1);
                            final rawName = (item['customer_name'] ?? '').toString().trim();
                            final customerName = rawName.isNotEmpty
                                ? rawName
                                : '${'new_customer_label'.tr} $idxNum';
                            final date = (item['date_time_text'] ?? item['date'] ?? '').toString().trim();
                            final reward = (item['return_amount'] as num?)?.toDouble() ??
                                (item['commission'] as num?)?.toDouble() ??
                                0.0;

                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF143326) : const Color(0xFFEAF7EC),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      IconlyLight.profile,
                                      size: 19,
                                      color: _primaryGreen,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          customerName,
                                          style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: textDark,
                                          ),
                                        ),
                                        if (date.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            date,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 11.5,
                                              color: textSub,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const SarCurrencyWidget(size: 11, color: _primaryGreen),
                                            const SizedBox(width: 3),
                                            Text(
                                              '${reward.toStringAsFixed(2)} +',
                                              style: const TextStyle(
                                                fontFamily: 'Tajawal',
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                color: _primaryGreen,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isDark ? const Color(0xFF143326) : const Color(0xFFEAF7EC),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'registered_status_badge'.tr,
                                          style: const TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: _primaryGreen,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
