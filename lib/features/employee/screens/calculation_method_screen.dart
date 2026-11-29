import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// G15: Growth Specialist Calculation Method Explainer Screen
/// Transparently explains effective working hours (8h), unresponsive visit cap (20m),
/// wasted time, deductions, and referral commissions. Supports Dark & Light Mode.
class CalculationMethodScreen extends StatelessWidget {
  final int unresponsiveCapMinutes;

  const CalculationMethodScreen({
    super.key,
    this.unresponsiveCapMinutes = 20,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF11151C) : const Color(0xFFF8F9FA);
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final borderColor = isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
    final titleColor = isDark ? Colors.white : const Color(0xFF111827);
    final bodyColor = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: titleColor, size: 20),
          onPressed: () => Get.back(),
        ),
        title: Text(
          'calc_method_title'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildRuleCard(
            icon: Icons.access_time_filled_rounded,
            accent: const Color(0xFF30913F),
            title: 'calc_rule_effective_hours_title'.tr,
            description: 'calc_rule_effective_hours_desc'.tr,
            cardBg: cardBg,
            borderColor: borderColor,
            titleColor: titleColor,
            bodyColor: bodyColor,
          ),
          const SizedBox(height: 12),
          _buildRuleCard(
            icon: Icons.timer_outlined,
            accent: const Color(0xFFD97706),
            title: 'calc_rule_unresponsive_cap_title'.tr,
            description: 'calc_rule_unresponsive_cap_desc'
                .tr
                .replaceAll('{minutes}', unresponsiveCapMinutes.toString()),
            cardBg: cardBg,
            borderColor: borderColor,
            titleColor: titleColor,
            bodyColor: bodyColor,
          ),
          const SizedBox(height: 12),
          _buildRuleCard(
            icon: Icons.free_breakfast_rounded,
            accent: const Color(0xFF2563EB),
            title: 'calc_rule_breaks_deductions_title'.tr,
            description: 'calc_rule_breaks_deductions_desc'.tr,
            cardBg: cardBg,
            borderColor: borderColor,
            titleColor: titleColor,
            bodyColor: bodyColor,
          ),
          const SizedBox(height: 12),
          _buildRuleCard(
            icon: Icons.gps_fixed_rounded,
            accent: const Color(0xFF7C3AED),
            title: 'calc_rule_gps_quality_title'.tr,
            description: 'calc_rule_gps_quality_desc'.tr,
            cardBg: cardBg,
            borderColor: borderColor,
            titleColor: titleColor,
            bodyColor: bodyColor,
          ),
        ],
      ),
    );
  }

  Widget _buildRuleCard({
    required IconData icon,
    required Color accent,
    required String title,
    required String description,
    required Color cardBg,
    required Color borderColor,
    required Color titleColor,
    required Color bodyColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 22),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    height: 1.6,
                    color: bodyColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
