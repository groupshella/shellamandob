import 'package:flutter/material.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import '../controllers/store_visits_controller.dart';
import '../models/store_visit_model.dart';
import 'submit_visit_summary_screen.dart';

/// Completed Visits Screen — Figma `8893:71093` ("زيارات المكتملة اليوم")
class CompletedVisitsScreen extends StatelessWidget {
  const CompletedVisitsScreen({super.key});

  static const Color _primaryGreen = Color(0xFF30913F);

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;
        final scaffoldBg =
            isDark ? const Color(0xFF121418) : const Color(0xFFF8F9FA);
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final borderColor =
            isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
        final textColor = isDark ? Colors.white : const Color(0xFF111B18);
        final subTextColor =
            isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
        final btnBg =
            isDark ? const Color(0xFF252B37) : const Color(0xFFF3F4F6);

        return Scaffold(
          backgroundColor: scaffoldBg,
          appBar: AppBar(
            backgroundColor: cardBg,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: true,
            leading: IconButton(
              icon: Icon(
                isRtl ? IconlyLight.arrowRight2 : IconlyLight.arrowLeft2,
                size: 20,
                color: textColor,
              ),
              onPressed: () => Get.back(),
            ),
            title: Text(
              'completed_visits_title'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
          ),
          body: GetBuilder<StoreVisitsController>(
            builder: (controller) {
              final completed = controller.allVisits
                  .where((v) => v.visitStatus == StoreVisitStatus.completed)
                  .toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border(
                        bottom: BorderSide(color: borderColor, width: 0.8),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'completed_visits_today_title'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'completed_visits_count_label'
                              .trParams({'count': '${completed.length}'}),
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 13,
                            color: subTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: completed.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 52,
                                  color: subTextColor,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'no_completed_visits_today'.tr,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: subTextColor,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: completed.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (_, index) {
                              final visit = completed[index];
                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: borderColor),
                                  boxShadow: isDark
                                      ? null
                                      : const [
                                          BoxShadow(
                                            color: Color(0x0A000000),
                                            blurRadius: 8,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            visit.storeName,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: _primaryGreen,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            'status_completed'.tr,
                                            style: const TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(IconlyLight.location,
                                            size: 14, color: subTextColor),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            visit.address.isNotEmpty
                                                ? visit.address
                                                : 'not_specified_address'.tr,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 12.5,
                                              color: subTextColor,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Icon(IconlyLight.timeCircle,
                                            size: 14, color: subTextColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          visit.localizedTimeSlot.isNotEmpty
                                              ? visit.localizedTimeSlot
                                              : '--:--',
                                          style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 12,
                                            color: subTextColor,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Icon(IconlyLight.discovery,
                                            size: 14, color: subTextColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${visit.distanceKm.toStringAsFixed(1)} ${'distance_km'.tr}',
                                          style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 12,
                                            color: subTextColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      height: 44,
                                      child: ElevatedButton(
                                        onPressed: () {
                                          Get.to(
                                            () => SubmitVisitSummaryScreen(
                                              visit: visit,
                                              isReadOnly: true,
                                            ),
                                          );
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: btnBg,
                                          foregroundColor: textColor,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                        child: Text(
                                          'details'.tr,
                                          style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
