import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/store_visit_model.dart';

/// Visit Outcome Bottom Sheet — Figma 10328:48744 + Mr. Ali Note 10324:33062 (#7)
/// 5 approved outcomes:
/// 1. interested_owner_decision (مهتم بانتظار قرار المالك)
/// 2. contract_signed (تعاقد)
/// 3. enterprise_group (حساب كبير / مجموعة)
/// 4. rejected (رفض التعاقد)
/// 5. decision_maker_absent (صاحب القرار غير موجود)
class VisitOutcomeOption {
  final String key;
  final String titleKey;
  final String subtitleKey;
  final StorePipelineStep pipelineStep;
  final bool requiresSchedule;

  const VisitOutcomeOption({
    required this.key,
    required this.titleKey,
    required this.subtitleKey,
    required this.pipelineStep,
    this.requiresSchedule = false,
  });
}

class VisitOutcomeBottomSheet extends StatefulWidget {
  final ValueChanged<VisitOutcomeOption> onConfirm;

  const VisitOutcomeBottomSheet({super.key, required this.onConfirm});

  static const List<VisitOutcomeOption> options = [
    VisitOutcomeOption(
      key: 'interested_owner_decision',
      titleKey: 'outcome_interested_title',
      subtitleKey: 'outcome_interested_sub',
      pipelineStep: StorePipelineStep.interested,
    ),
    VisitOutcomeOption(
      key: 'contract_signed',
      titleKey: 'outcome_contracted_title',
      subtitleKey: 'outcome_contracted_sub',
      pipelineStep: StorePipelineStep.contractSigned,
    ),
    VisitOutcomeOption(
      key: 'enterprise_group',
      titleKey: 'outcome_enterprise_title',
      subtitleKey: 'outcome_enterprise_sub',
      pipelineStep: StorePipelineStep.negotiating,
    ),
    VisitOutcomeOption(
      key: 'rejected',
      titleKey: 'outcome_rejected_title',
      subtitleKey: 'outcome_rejected_sub',
      pipelineStep: StorePipelineStep.rejected,
    ),
    VisitOutcomeOption(
      key: 'decision_maker_absent',
      titleKey: 'outcome_absent_title',
      subtitleKey: 'outcome_absent_sub',
      pipelineStep: StorePipelineStep.notMet,
      requiresSchedule: true,
    ),
  ];

  static Future<VisitOutcomeOption?> show(BuildContext context) {
    return showModalBottomSheet<VisitOutcomeOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => VisitOutcomeBottomSheet(
        onConfirm: (opt) => Navigator.of(ctx).pop(opt),
      ),
    );
  }

  @override
  State<VisitOutcomeBottomSheet> createState() => _VisitOutcomeBottomSheetState();
}

class _VisitOutcomeBottomSheetState extends State<VisitOutcomeBottomSheet> {
  static const Color _primaryGreen = Color(0xFF30913F);
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111B18);
    final subText = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF555555);
    final unselectedBg = isDark ? const Color(0xFF252B37) : const Color(0xFFF9FAFB);
    final selectedBg = isDark ? const Color(0xFF163E20) : const Color(0xFFE8F5E9);
    final borderColor = isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: borderColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'end_visit_title'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'end_visit_outcome_question'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: subText,
                ),
              ),
              const SizedBox(height: 16),
              ...List.generate(VisitOutcomeBottomSheet.options.length, (i) {
                final opt = VisitOutcomeBottomSheet.options[i];
                final isSelected = i == _selectedIndex;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _selectedIndex = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? selectedBg : unselectedBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected ? _primaryGreen : borderColor,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  opt.titleKey.tr,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  opt.subtitleKey.tr,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 12,
                                    color: subText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Icon(
                            isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            color: isSelected ? _primaryGreen : subText,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _selectedIndex == null
                      ? null
                      : () => widget.onConfirm(
                            VisitOutcomeBottomSheet.options[_selectedIndex!],
                          ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    disabledBackgroundColor:
                        isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB),
                    disabledForegroundColor:
                        isDark ? const Color(0xFF6B7280) : const Color(0xFF4B5563),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'continue_btn'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _selectedIndex == null
                          ? (isDark
                              ? const Color(0xFF9CA3AF)
                              : const Color(0xFF4B5563))
                          : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
