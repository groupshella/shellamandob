import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import '../controllers/store_visits_controller.dart';
import '../models/store_visit_model.dart';
import 'visit_summary_screen.dart';

/// Drafts Screen — Figma 10325:48253 ("المسودة — زيارات الغير مكتملة اليوم")
/// Text fields only may be completed until end of shift (no new photos, timer does not restart).
class VisitDraftsScreen extends StatelessWidget {
  const VisitDraftsScreen({super.key});

  static const Color _primaryGreen = Color(0xFF30913F);

  String _remainingUntilEndOfDay() {
    final now = DateTime.now();
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59);
    final diff = endOfDay.difference(now);
    final h = diff.inHours.clamp(0, 23);
    final m = (diff.inMinutes % 60).clamp(0, 59);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;
        final scaffoldBg = isDark ? const Color(0xFF121418) : const Color(0xFFF8F9FA);
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final borderColor = isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
        final textColor = isDark ? Colors.white : const Color(0xFF111B18);
        final subTextColor = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
        final chipBg = isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
        final btnBg = isDark ? const Color(0xFF252B37) : const Color(0xFFF3F4F6);

        return Scaffold(
          backgroundColor: scaffoldBg,
          appBar: AppBar(
            backgroundColor: cardBg,
            elevation: 0,
            centerTitle: true,
            title: Text(
              'draft_visits_title'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            leading: IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: textColor),
              onPressed: () => Get.back(),
            ),
          ),
          body: GetBuilder<StoreVisitsController>(
            builder: (controller) {
              final drafts = controller.draftVisits;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: cardBg,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'incomplete_visits_today_title'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'incomplete_visits_count'.trParams({'count': '${drafts.length}'}),
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13,
                                color: subTextColor,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF3B280E) : const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.hourglass_bottom_rounded,
                                    size: 14,
                                    color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'remaining_until_end_of_shift'.trParams({'time': _remainingUntilEndOfDay()}),
                                    style: TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'draft_text_only_policy_hint'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 11.5,
                            color: subTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: drafts.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.assignment_turned_in_outlined, size: 52, color: subTextColor),
                                const SizedBox(height: 12),
                                Text(
                                  'no_draft_visits_today'.tr,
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
                            itemCount: drafts.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (_, index) {
                              final StoreVisitModel draft = drafts[index];
                              final dt = draft.startedAt;
                              final timeText = dt != null
                                  ? '${dt.hour % 12 == 0 ? 12 : dt.hour % 12}:${dt.minute.toString().padLeft(2, '0')} ${dt.hour < 12 ? 'am_period'.tr : 'pm_period'.tr}'
                                  : '--:--';

                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            draft.storeName,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: chipBg,
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            'draft_badge'.tr,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (draft.address.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Icon(Icons.location_on_outlined, size: 15, color: subTextColor),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              draft.address,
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
                                    ],
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(Icons.access_time_rounded, size: 14, color: subTextColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          timeText,
                                          style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: subTextColor),
                                        ),
                                        const SizedBox(width: 14),
                                        Icon(Icons.location_on_outlined, size: 14, color: subTextColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${draft.distanceKm.toStringAsFixed(1)} ${'distance_km'.tr}',
                                          style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: subTextColor),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      height: 44,
                                      child: ElevatedButton(
                                        onPressed: () {
                                          Get.to(() => VisitSummaryScreen(visit: draft));
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: btnBg,
                                          foregroundColor: textColor,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(12),
                                            side: BorderSide(color: _primaryGreen.withValues(alpha: 0.25)),
                                          ),
                                        ),
                                        child: Text(
                                          'complete_draft_data_btn'.tr,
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
