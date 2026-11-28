import 'package:sixam_mart/features/employee/visits/domain/visit_data_validator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import '../../../../common/controllers/theme_controller.dart';
import '../../../../common/widgets/custom_snackbar.dart';
import '../controllers/store_visits_controller.dart';
import '../models/not_closing_reason.dart';
import '../models/store_visit_model.dart';
import '../widgets/cr_scanner_dialog.dart';
import '../widgets/merchant_promo_library_bottom_sheet.dart';
import 'contract_signing_screen.dart';
import 'follow_up_task_screen.dart';
import 'submit_visit_summary_screen.dart';
import '../widgets/store_visit_embedded_map_widget.dart';
import '../widgets/decision_maker_card_widget.dart';
import '../widgets/store_contacts_section_widget.dart';
import '../../../chat/screens/chat_screen.dart';

class VisitSummaryScreen extends StatefulWidget {
  final StoreVisitModel visit;
  final bool isReadOnly;

  const VisitSummaryScreen({
    super.key,
    required this.visit,
    this.isReadOnly = false,
  });

  @override
  State<VisitSummaryScreen> createState() => _VisitSummaryScreenState();
}

class _InterestOptionItem {
  final String key;
  final String label;
  const _InterestOptionItem({required this.key, required this.label});
}

class _VisitSummaryScreenState extends State<VisitSummaryScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);

  late bool _isEditable;

  List<_InterestOptionItem> get _interestOptions => [
        _InterestOptionItem(
            key: 'requested_grace_period', label: 'requested_grace_period'.tr),
        _InterestOptionItem(key: 'interested', label: 'interested'.tr),
        _InterestOptionItem(
            key: 'very_interested', label: 'very_interested'.tr),
        _InterestOptionItem(
            key: 'needs_follow_up', label: 'needs_follow_up'.tr),
        _InterestOptionItem(key: 'not_interested', label: 'not_interested'.tr),
      ];

  bool _isObstaclesDropdownOpen = false;

  @override
  void initState() {
    super.initState();
    _isEditable = !widget.isReadOnly ||
        widget.visit.visitStatus == StoreVisitStatus.followUp;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.isRegistered<StoreVisitsController>()) {
        final controller = Get.find<StoreVisitsController>();
        controller.storeNameController.text = widget.visit.storeName;
        controller.managerNameController.text = widget.visit.managerName;
        controller.phoneController.text = widget.visit.phone;
        controller.openingsController.text =
            widget.visit.openingsCount.toString();
        controller.crNumberController.text = widget.visit.crNumber;
        controller.setCrRefused(widget.visit.crRefused);
        controller.crRefusedReasonController.text = widget.visit.crRefusedReason ?? '';
        controller.clearCrVerification();
        final initialCr = widget.visit.crNumber.replaceAll(RegExp(r'\D'), '');
        if (initialCr.length == 10) {
          controller.verifyCommercialRegister(initialCr);
        }
        // storeId is only real for visits tied to an actual stores-table
        // record; a field-discovered store (typed by the marketer, no
        // pre-existing merchant account) has no storeId, so there's no
        // contacts registry to fetch -- falling back to the visit's own id
        // here used to look like a store id and 404 on the backend.
        controller.loadContactsForVisit(widget.visit);
        controller.commitmentsController.text =
            widget.visit.nextFollowUpCommitments ?? '';
        controller.confidentialNotesController.text =
            widget.visit.confidentialNotes ?? '';
        controller.setPipelineStep(widget.visit.pipelineStep);
        if (widget.visit.interestStatus != null &&
            widget.visit.interestStatus!.isNotEmpty) {
          controller.setInterestStatus(widget.visit.interestStatus!);
        }
        final existingObstacle = widget.visit.obstaclesNotes;
        if (existingObstacle != null && existingObstacle.isNotEmpty) {
          if (StoreVisitsController.predefinedObstacles
              .contains(existingObstacle)) {
            controller.setSelectedObstacle(existingObstacle);
          } else {
            controller.setSelectedObstacle('سبب آخر');
            controller.otherReasonController.text = existingObstacle;
          }
        } else {
          controller.setSelectedObstacle(null);
        }
        if (widget.visit.closingReason != null) {
          final reasonText = widget.visit.localizedClosingReason;
          controller.reasonNotMetController.text = reasonText;
          controller.reasonRejectedController.text = reasonText;
          controller.reasonDisqualifiedController.text = reasonText;
        }
      }
    });
  }

  void _syncInputsToController(StoreVisitsController controller) {
    controller.registerActivity();
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;
        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final screenBg = isDark ? const Color(0xFF121418) : Colors.white;
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final darkText = isDark ? Colors.white : const Color(0xFF111B18);
        final subText =
            isDark ? const Color(0xFF9CA3AF) : const Color(0xFF555555);
        final inputFill =
            isDark ? const Color(0xFF252B37) : const Color(0xFFF6F5F8);
        final selectedBg =
            isDark ? const Color(0xFF163E20) : const Color(0xFFEBFEEB);
        final unselectedBg =
            isDark ? const Color(0xFF252B37) : Colors.white;
        final unselectedBorder =
            isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
        final borderColor =
            isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);

        return GetBuilder<StoreVisitsController>(
          init: Get.isRegistered<StoreVisitsController>()
              ? Get.find<StoreVisitsController>()
              : Get.put(StoreVisitsController(), permanent: true),
          autoRemove: false,
          builder: (controller) {
            final currentVisit = widget.isReadOnly
                ? widget.visit
                : (controller.activeVisit ?? widget.visit);
            final isContract = controller.selectedPipelineStep ==
                StorePipelineStep.contractSigned;

            return Scaffold(
              backgroundColor: screenBg,
              appBar: AppBar(
                backgroundColor: screenBg,
                elevation: 0,
                scrolledUnderElevation: 0,
                centerTitle: true,
                leading: IconButton(
                  onPressed: () => Get.back(),
                  icon: Transform.flip(
                    flipX: !isRtl,
                    child: SvgPicture.asset(
                      'assets/image/figma_arrow_right.svg',
                      width: 24,
                      height: 24,
                      colorFilter: ColorFilter.mode(
                        darkText,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
                title: Text(
                  'visit_summary'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: darkText,
                  ),
                ),
                actions: [
                  if (currentVisit.visitStatus == StoreVisitStatus.followUp)
                    Container(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF3B1F56)
                            : const Color(0xFFDFD3F5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: isDark
                                ? const Color(0xFF7861A6)
                                : const Color(0xFFC7B3E8)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.schedule_rounded,
                              size: 14,
                              color: isDark
                                  ? const Color(0xFFC084FC)
                                  : const Color(0xFF7861A6)),
                          const SizedBox(width: 4),
                          Text(
                            'needs_follow_up'.tr,
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? const Color(0xFFC084FC)
                                  : const Color(0xFF7861A6),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (currentVisit.visitStatus ==
                      StoreVisitStatus.completed)
                    Container(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF163E20)
                            : const Color(0xFFEBFEEB),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: isDark
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFB8F2BD)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle_rounded,
                              size: 14, color: _primaryGreen),
                          const SizedBox(width: 4),
                          Text(
                            'completed_visit_badge'.tr,
                            style: const TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _primaryGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (!_isEditable)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _isEditable = true;
                        });
                      },
                      icon: const Icon(Icons.edit_outlined,
                          size: 16, color: _primaryGreen),
                      label: Text(
                        'edit'.tr,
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
              body: SingleChildScrollView(
                padding:
                    const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.isReadOnly &&
                        (currentVisit.visitStatus ==
                                StoreVisitStatus.inProgress ||
                            controller.activeVisit != null))
                      _buildLiveTimerCard(
                        controller: controller,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        darkText: darkText,
                        subText: subText,
                      ),

                    // موقع المتجر على الخريطة
                    _buildSectionHeader('store_location_and_address'.tr, darkText),
                    const SizedBox(height: 8),
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        if (currentVisit.address.isNotEmpty) ...[
                          Row(
                            children: [
                              const Icon(IconlyLight.location,
                                  size: 16, color: _primaryGreen),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  currentVisit.address,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: darkText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                        StoreVisitEmbeddedMapWidget(
                            visit: currentVisit, height: 160),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 1. بيانات المحل (Figma Container 8915:35142)
                    _buildSectionHeader('store_data'.tr, darkText),
                    const SizedBox(height: 8),
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        _buildInputField(
                          label: 'openings_count'.tr,
                          controller: controller.openingsController,
                          hintText: 'openings_example'.tr,
                          keyboardType: TextInputType.number,
                          readOnly: !_isEditable,
                          initialValue: currentVisit.openingsCount.toString(),
                          onChanged: (_) => _syncInputsToController(controller),
                          darkText: darkText,
                          inputFill: inputFill,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                        // CR Number with Unified OCR Scanner suffix & label
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildInputField(
                              label: isContract
                                  ? 'cr_number'.tr
                                  : '${'cr_number'.tr} (${'optional'.tr})',
                              controller: controller.crNumberController,
                              hintText: '1010XXXXXX',
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(10),
                              ],
                              readOnly: !_isEditable,
                              initialValue: currentVisit.crNumber,
                              onChanged: (val) {
                                _syncInputsToController(controller);
                                final clean = val.replaceAll(RegExp(r'\D'), '');
                                if (clean.length == 10) {
                                  controller.verifyCommercialRegister(clean);
                                } else {
                                  controller.clearCrVerification();
                                }
                              },
                              darkText: darkText,
                              inputFill: inputFill,
                              isDark: isDark,
                              suffixIcon: _isEditable
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                      child: InkWell(
                                        onTap: () {
                                          CrScannerDialog.show(
                                            context,
                                            onCrDetected: (cr) {
                                              final clean =
                                                  cr.replaceAll(RegExp(r'\D'), '');
                                              controller.crNumberController.text =
                                                  clean;
                                              _syncInputsToController(controller);
                                              if (clean.length == 10) {
                                                controller.verifyCommercialRegister(
                                                    clean);
                                              } else {
                                                controller.clearCrVerification();
                                              }
                                            },
                                          );
                                        },
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? const Color(0xFF163E20)
                                                : const Color(0xFFEBFEEB),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                                color: const Color(0xFF30913F)
                                                    .withValues(alpha: 0.3)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SvgPicture.asset(
                                                'assets/image/figma_summary_scan_barcode.svg',
                                                width: 16,
                                                height: 16,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'cr_scan_ocr_title'.tr,
                                                style: const TextStyle(
                                                  fontFamily: 'Tajawal',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                  color: Color(0xFF30913F),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                            // Verification Status Result
                            if (controller.isVerifyingCr)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Row(
                                  children: [
                                    const SizedBox(
                                        width: 12,
                                        height: 12,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Color(0xFF30913F))),
                                    const SizedBox(width: 6),
                                    Text('verifying_cr_in_progress'.tr,
                                        style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 11,
                                            color: subText)),
                                  ],
                                ),
                              )
                            else if (controller.crVerificationResult != null &&
                                controller.crNumberController.text
                                        .trim()
                                        .replaceAll(RegExp(r'\D'), '')
                                        .length ==
                                    10)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: (controller.crVerificationResult![
                                                    'is_valid'] ==
                                                true &&
                                            controller.crVerificationResult![
                                                    'is_already_registered'] !=
                                                true)
                                        ? (isDark
                                            ? const Color(0xFF163E20)
                                            : const Color(0xFFF0FDF4))
                                        : (isDark
                                            ? const Color(0xFF2B2520)
                                            : const Color(0xFFFFFBEB)),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: (controller.crVerificationResult![
                                                      'is_valid'] ==
                                                  true &&
                                              controller.crVerificationResult![
                                                      'is_already_registered'] !=
                                                  true)
                                          ? _primaryGreen.withValues(alpha: 0.25)
                                          : const Color(0xFFF59E0B).withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        (controller.crVerificationResult![
                                                        'is_valid'] ==
                                                    true &&
                                                controller.crVerificationResult![
                                                        'is_already_registered'] !=
                                                    true)
                                            ? Icons.verified_rounded
                                            : Icons.warning_amber_rounded,
                                        size: 14,
                                        color: (controller.crVerificationResult![
                                                        'is_valid'] ==
                                                    true &&
                                                controller.crVerificationResult![
                                                        'is_already_registered'] !=
                                                    true)
                                            ? const Color(0xFF30913F)
                                            : const Color(0xFFD97706),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          controller.crVerificationResult![
                                                      'message']
                                                  ?.toString() ??
                                              '',
                                          style: TextStyle(
                                            fontFamily: 'Tajawal',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: (controller.crVerificationResult![
                                                            'is_valid'] ==
                                                        true &&
                                                    controller.crVerificationResult![
                                                            'is_already_registered'] !=
                                                        true)
                                                ? const Color(0xFF30913F)
                                                : const Color(0xFFD97706),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (!isContract)
                          _buildCrRefusedSection(
                            controller: controller,
                            darkText: darkText,
                            subText: subText,
                            inputFill: inputFill,
                            isDark: isDark,
                          ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // 2. بيانات المسؤول (Figma Container 8940:108585)
                    _buildSectionHeader('manager_data'.tr, darkText),
                    const SizedBox(height: 8),
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        CheckboxListTile(
                          value: controller.contactRefused,
                          onChanged: _isEditable ? (v) => controller.setContactRefused(v ?? false) : null,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: _primaryGreen,
                          title: Text(
                            'contact_refused_by_merchant'.tr,
                            style: TextStyle(fontFamily: 'Tajawal', fontSize: 13, fontWeight: FontWeight.w600, color: darkText),
                          ),
                          subtitle: Text(
                            'contact_refused_by_merchant_hint'.tr,
                            style: TextStyle(fontFamily: 'Tajawal', fontSize: 11, color: subText),
                          ),
                        ),
                        if (!controller.contactRefused) ...[
                        _buildInputField(
                          label: 'manager_name'.tr,
                          controller: controller.managerNameController,
                          hintText: 'enter_name'.tr,
                          readOnly: !_isEditable,
                          initialValue: currentVisit.managerName,
                          onChanged: (_) => _syncInputsToController(controller),
                          darkText: darkText,
                          inputFill: inputFill,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                        _buildInputField(
                          label: 'phone_number'.tr,
                          controller: controller.phoneController,
                          hintText: '05XXXXXXXX',
                          keyboardType: TextInputType.phone,
                          readOnly: !_isEditable,
                          initialValue: currentVisit.phone,
                          onChanged: (_) => _syncInputsToController(controller),
                          darkText: darkText,
                          inputFill: inputFill,
                          isDark: isDark,
                        ),
                        ],
                        const SizedBox(height: 12),
                        _buildInputField(
                          label: 'visit_notes_label'.tr,
                          controller: controller.visitNotesController,
                          hintText: 'visit_notes_what_manager_said_hint'.tr,
                          readOnly: !_isEditable,
                          initialValue: currentVisit.visitNotes,
                          onChanged: (_) {},
                          maxLines: 4,
                          darkText: darkText,
                          inputFill: inputFill,
                          isDark: isDark,
                        ),
                      ],
                    ),

                    // [R03] سجل جهات اتصال المتجر والتدريب والموافقة
                    StoreContactsSectionWidget(
                      controller: controller,
                      visit: currentVisit,
                      isDark: isDark,
                      readOnly: !_isEditable,
                    ),

                    const SizedBox(height: 16),

                    // 3. حالة الاهتمام (Figma Node 8937:108427, 8942:1746, 8945:23023)
                    _buildSectionHeader('interest_status_title'.tr, darkText),
                    const SizedBox(height: 8),
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _buildInterestChip(
                              _interestOptions[2],
                              controller,
                              selectedBg: selectedBg,
                              unselectedBg: unselectedBg,
                              unselectedBorder: unselectedBorder,
                              darkText: darkText,
                            ), // مهتم جدًا
                            _buildInterestChip(
                              _interestOptions[1],
                              controller,
                              selectedBg: selectedBg,
                              unselectedBg: unselectedBg,
                              unselectedBorder: unselectedBorder,
                              darkText: darkText,
                            ), // مهتم
                            _buildInterestChip(
                              _interestOptions[0],
                              controller,
                              selectedBg: selectedBg,
                              unselectedBg: unselectedBg,
                              unselectedBorder: unselectedBorder,
                              darkText: darkText,
                            ), // طلب مهلة
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildInterestChip(
                              _interestOptions[4],
                              controller,
                              selectedBg: selectedBg,
                              unselectedBg: unselectedBg,
                              unselectedBorder: unselectedBorder,
                              darkText: darkText,
                            ), // غير مهتم
                            const SizedBox(width: 12),
                            _buildInterestChip(
                              _interestOptions[3],
                              controller,
                              selectedBg: selectedBg,
                              unselectedBg: unselectedBg,
                              unselectedBorder: unselectedBorder,
                              darkText: darkText,
                            ), // يحتاج متابعة
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // 4. مرحلة البيع (Figma Node 8937:108427, 8942:1746, 8945:23023)
                    _buildSectionHeader('sales_stage_title'.tr, darkText),
                    const SizedBox(height: 4),
                    Text(
                      'sales_stage_subtitle'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: subText,
                      ),
                    ),
                    const SizedBox(height: 10),

                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        _buildSalesStageGrid(
                          controller,
                          !_isEditable,
                          currentVisit.pipelineStep,
                          selectedBg: selectedBg,
                          unselectedBg: unselectedBg,
                          unselectedBorder: unselectedBorder,
                          darkText: darkText,
                          isDark: isDark,
                        ),

                        // Dynamic Banner for Contract Signed (Figma Container 8945:22738)
                        if (controller.selectedPipelineStep ==
                            StorePipelineStep.contractSigned) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF163E20)
                                      .withValues(alpha: 0.5)
                                  : const Color(0xFFEBFEEB),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: _primaryGreen, width: 1),
                            ),
                            child: Text(
                              'complete_form_to_sign_hint'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFF166534),
                              ),
                            ),
                          ),
                        ],

                        // Dynamic Banner for Follow-up Stages (Figma Container 8943:1938, 8943:22632, etc.)
                        if (controller.selectedPipelineStep ==
                                StorePipelineStep.interested ||
                            controller.selectedPipelineStep ==
                                StorePipelineStep.presented ||
                            controller.selectedPipelineStep ==
                                StorePipelineStep.negotiating ||
                            controller.selectedPipelineStep ==
                                StorePipelineStep.gracePeriod) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF163E20)
                                      .withValues(alpha: 0.5)
                                  : const Color(0xFFEBFEEB),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: _primaryGreen, width: 1),
                            ),
                            child: Text(
                              'auto_schedule_follow_up_hint'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFF166534),
                              ),
                            ),
                          ),
                        ],

                        // Conditional reason when 'لم تتم المقابلة' is selected (Figma Node 8942:1746 & 8945:23023)
                        if (controller.selectedPipelineStep ==
                            StorePipelineStep.notMet) ...[
                          const SizedBox(height: 14),
                          _buildInputField(
                            label: 'reason_for_not_meeting'.tr,
                            controller: controller.reasonNotMetController,
                            hintText: 'enter_reason_hint'.tr,
                            readOnly: !_isEditable,
                            initialValue: currentVisit.closingReason,
                            onChanged: (_) =>
                                _syncInputsToController(controller),
                            darkText: darkText,
                            inputFill: inputFill,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 14),
                          DecisionMakerCardWidget(
                            controller: controller,
                            visit: currentVisit,
                            isDark: isDark,
                            readOnly: !_isEditable,
                          ),
                        ],

                        // Conditional reason when 'رفض' is selected (Figma Node 8945:22775)
                        if (controller.selectedPipelineStep ==
                            StorePipelineStep.rejected) ...[
                          const SizedBox(height: 14),
                          _buildInputField(
                            label: 'reason_for_rejection'.tr,
                            controller: controller.reasonRejectedController,
                            hintText: 'enter_reason_hint'.tr,
                            readOnly: !_isEditable,
                            initialValue: currentVisit.closingReason,
                            onChanged: (_) =>
                                _syncInputsToController(controller),
                            darkText: darkText,
                            inputFill: inputFill,
                            isDark: isDark,
                          ),
                        ],

                        // Conditional reason when 'غير مؤهل' is selected (Figma Node 8945:22818)
                        if (controller.selectedPipelineStep ==
                            StorePipelineStep.notQualified) ...[
                          const SizedBox(height: 14),
                          _buildInputField(
                            label: 'reason_for_disqualification'.tr,
                            controller: controller.reasonDisqualifiedController,
                            hintText: 'enter_reason_hint'.tr,
                            readOnly: !_isEditable,
                            initialValue: currentVisit.closingReason,
                            onChanged: (_) =>
                                _syncInputsToController(controller),
                            darkText: darkText,
                            inputFill: inputFill,
                            isDark: isDark,
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Merchant Promo Library Interactive Card (Figma Node 9700:28146)
                    InkWell(
                      onTap: () {
                        MerchantPromoLibraryBottomSheet.show(
                          context,
                          storeId: currentVisit.storeId,
                          visitId: currentVisit.id,
                          storeName: currentVisit.storeName,
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF15261A)
                              : const Color(0xFFF9FFF9),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.2 : 0.05),
                              blurRadius: 5,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            SvgPicture.asset(
                              'assets/image/figma_summary_advertising.svg',
                              width: 24,
                              height: 24,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ready_offers_for_merchant'.tr,
                                    style: TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: darkText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'instant_promos_enable_desc'.tr,
                                    style: TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: subText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Transform.flip(
                              flipX: !isRtl,
                              child: SvgPicture.asset(
                                'assets/image/figma_visit_arrow_left.svg',
                                width: 20,
                                height: 20,
                                colorFilter: ColorFilter.mode(
                                  subText,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 5. الالتزامات والمعوقات (Figma Container 8937:108427, 8945:23023 & 9137:91112)
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        _buildInputField(
                          label: 'required_commitments_label'.tr,
                          controller: controller.commitmentsController,
                          hintText: 'commitments_hint'.tr,
                          readOnly: !_isEditable,
                          initialValue: currentVisit.nextFollowUpCommitments,
                          onChanged: (_) => _syncInputsToController(controller),
                          darkText: darkText,
                          inputFill: inputFill,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 14),
                        _buildObstaclesDropdown(
                          controller: controller,
                          darkText: darkText,
                          inputFill: inputFill,
                          cardBg: cardBg,
                          borderColor: borderColor,
                          isDark: isDark,
                        ),
                      ],
                    ),

                    // Display Confidential Report if exists
                    if (currentVisit.confidentialNotes != null &&
                        currentVisit.confidentialNotes!.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _buildSectionHeader('confidential_report'.tr, darkText),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xFF252B37) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: isDark
                                  ? const Color(0xFF854D0E)
                                  : const Color(0xFFFEF08A)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(IconlyLight.shieldDone,
                                color: Color(0xFFCA8A04), size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                currentVisit.confidentialNotes!,
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  color: isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFF854D0E),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),
                  ],
                ),
              ),
              bottomNavigationBar: _buildBottomBar(
                context,
                controller,
                currentVisit,
                isContract,
                isDark: isDark,
                cardBg: cardBg,
                borderColor: borderColor,
                darkText: darkText,
                subText: subText,
                inputFill: inputFill,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSectionHeader(String title, Color darkText) {
    return Text(
      title,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: darkText,
      ),
    );
  }

  Widget _buildCardContainer({
    required List<Widget> children,
    required Color cardBg,
    required Color borderColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  /// "Merchant refused to share the CR" toggle + mandatory reason.
  Widget _buildCrRefusedSection({
    required StoreVisitsController controller,
    required Color darkText,
    required Color subText,
    required Color inputFill,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            value: controller.crRefused,
            onChanged: _isEditable ? (v) => controller.setCrRefused(v ?? false) : null,
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: _primaryGreen,
            title: Text(
              'cr_refused_by_merchant'.tr,
              style: TextStyle(fontFamily: 'Tajawal', fontSize: 13, fontWeight: FontWeight.w600, color: darkText),
            ),
            subtitle: Text(
              'cr_refused_by_merchant_hint'.tr,
              style: TextStyle(fontFamily: 'Tajawal', fontSize: 11, color: subText),
            ),
          ),
          if (controller.crRefused)
            _buildInputField(
              label: 'cr_refused_reason'.tr,
              controller: controller.crRefusedReasonController,
              hintText: 'cr_refused_reason_hint'.tr,
              readOnly: !_isEditable,
              onChanged: (_) {},
              darkText: darkText,
              inputFill: inputFill,
              isDark: isDark,
            ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false,
    String? initialValue,
    required ValueChanged<String> onChanged,
    required Color darkText,
    required Color inputFill,
    required bool isDark,
    Widget? suffixIcon,
    int maxLines = 1,
  }) {
    if (readOnly && controller.text.isEmpty && initialValue != null) {
      controller.text = initialValue;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: darkText,
            ),
          ),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: controller,
          readOnly: readOnly,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          maxLines: maxLines,
          minLines: 1,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: darkText,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 13,
              color: Color(0xFF9CA3AF),
            ),
            filled: true,
            fillColor: readOnly
                ? (isDark ? const Color(0xFF1E232D) : const Color(0xFFF6F5F8))
                : inputFill,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            suffixIcon: suffixIcon,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              borderSide: BorderSide(color: _primaryGreen, width: 1.2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInterestChip(
    _InterestOptionItem option,
    StoreVisitsController controller, {
    required Color selectedBg,
    required Color unselectedBg,
    required Color unselectedBorder,
    required Color darkText,
  }) {
    final isSelected = controller.selectedInterestStatus == option.key ||
        controller.selectedInterestStatus == option.label;
    return InkWell(
      onTap: !_isEditable
          ? null
          : () => controller.setInterestStatus(option.label),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : unselectedBg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected ? _primaryGreen : unselectedBorder,
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Text(
          option.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? _primaryGreen : darkText,
          ),
        ),
      ),
    );
  }

  // Figma Dropdown for المعوقات والمشاكل
  Widget _buildObstaclesDropdown({
    required StoreVisitsController controller,
    required Color darkText,
    required Color inputFill,
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
  }) {
    final selected = controller.selectedObstacle;
    final hasSelection = selected != null && selected.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'obstacles_and_issues_title'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: darkText,
          ),
        ),
        const SizedBox(height: 6),

        // Dropdown Selector Box
        InkWell(
          onTap: !_isEditable
              ? null
              : () {
                  setState(() {
                    _isObstaclesDropdownOpen = !_isObstaclesDropdownOpen;
                  });
                },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: inputFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _isObstaclesDropdownOpen
                    ? _primaryGreen
                    : Colors.transparent,
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    hasSelection ? selected : 'obstacles_dropdown_hint'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: hasSelection ? darkText : const Color(0xFF9CA3AF),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  _isObstaclesDropdownOpen
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: const Color(0xFF6B7280),
                  size: 22,
                ),
              ],
            ),
          ),
        ),

        // Expanded Dropdown List Options (Figma Node 8945:23023)
        if (_isObstaclesDropdownOpen) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: isDark
                      ? const Color(0xFF2B3240)
                      : const Color(0xFFE5E7EB),
                  width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: NotClosingReason.values.map((reason) {
                final isCurrent =
                    controller.selectedNotClosingReason == reason ||
                        controller.selectedClosingReason == reason.key ||
                        selected == reason.label;
                final isLast = reason == NotClosingReason.values.last;
                return InkWell(
                  onTap: () {
                    setState(() {
                      controller.setSelectedNotClosingReason(reason);
                      _isObstaclesDropdownOpen = false;
                    });
                    _syncInputsToController(controller);
                  },
                  borderRadius: BorderRadius.vertical(
                    top: reason == NotClosingReason.values.first
                        ? const Radius.circular(12)
                        : Radius.zero,
                    bottom: isLast ? const Radius.circular(12) : Radius.zero,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? (isDark
                              ? const Color(0xFF163E20).withValues(alpha: 0.4)
                              : const Color(0xFFF0FDF4))
                          : Colors.transparent,
                      border: isLast
                          ? null
                          : Border(
                              bottom: BorderSide(
                                color: isDark
                                    ? const Color(0xFF2B3240)
                                    : const Color(0xFFF3F4F6),
                                width: 1,
                              ),
                            ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            reason.label,
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 13,
                              fontWeight:
                                  isCurrent ? FontWeight.w700 : FontWeight.w500,
                              color: isCurrent ? _primaryGreen : darkText,
                            ),
                          ),
                        ),
                        if (isCurrent)
                          const Icon(Icons.check_circle_rounded,
                              color: _primaryGreen, size: 18),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],

        // Additional Input Field only when "سبب آخر" (other) is Selected (Figma Node 9137:91112)
        if (controller.selectedNotClosingReason == NotClosingReason.other ||
            controller.selectedClosingReason == 'other' ||
            selected == 'سبب آخر') ...[
          const SizedBox(height: 12),
          _buildInputField(
            label: 'specify_reason_label'.tr,
            controller: controller.otherReasonController,
            hintText: 'enter_reason_hint'.tr,
            readOnly: !_isEditable,
            onChanged: (val) {
              controller.setOtherReason(val);
              _syncInputsToController(controller);
            },
            darkText: darkText,
            inputFill: inputFill,
            isDark: isDark,
          ),
        ],
      ],
    );
  }

  // Figma 3-row grid for 8 Sales Stages with Stadium Capsule styling and Red Rejected theme
  Widget _buildSalesStageGrid(
    StoreVisitsController controller,
    bool readOnly,
    StorePipelineStep initialStep, {
    required Color selectedBg,
    required Color unselectedBg,
    required Color unselectedBorder,
    required Color darkText,
    required bool isDark,
  }) {
    final activeStep = readOnly ? initialStep : controller.selectedPipelineStep;

    final row1 = [
      StorePipelineStep.notMet,
      StorePipelineStep.presented,
      StorePipelineStep.interested,
    ];

    final row2 = [
      StorePipelineStep.gracePeriod,
      StorePipelineStep.negotiating,
      StorePipelineStep.contractSigned,
    ];

    final row3 = [
      StorePipelineStep.rejected,
      StorePipelineStep.notQualified,
    ];

    Widget buildStageButton(StorePipelineStep step) {
      final isSelected = activeStep == step;
      final isRejected = step == StorePipelineStep.rejected;
      final rejectedBg =
          isDark ? const Color(0xFF4C1D24) : const Color(0xFFFEECEC);
      const rejectedBorder = Color(0xFFE02D3C);
      const rejectedText = Color(0xFFE02D3C);

      final bg =
          isSelected ? (isRejected ? rejectedBg : selectedBg) : unselectedBg;
      final border = isSelected
          ? (isRejected ? rejectedBorder : _primaryGreen)
          : unselectedBorder;
      final textCol =
          isSelected ? (isRejected ? rejectedText : _primaryGreen) : darkText;

      return Expanded(
        child: InkWell(
          onTap: readOnly ? null : () => controller.setPipelineStep(step),
          borderRadius: BorderRadius.circular(24),
          child: Container(
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: border,
                width: isSelected ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    step.localizedLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: textCol,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (step == StorePipelineStep.negotiating ||
                    step == StorePipelineStep.contractSigned) ...[
                  const SizedBox(width: 3),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (isDark
                              ? const Color(0xFF163E20)
                              : const Color(0xFFD1FAE5))
                          : (isDark
                              ? const Color(0xFF252B37)
                              : const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '+30${'minutes_short'.tr}',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: isSelected
                            ? _primaryGreen
                            : (isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        // Row 1: لم تتم المقابلة | تم تقديم شلة | مهتم
        Row(
          children: row1.map(buildStageButton).toList(),
        ),
        const SizedBox(height: 8),

        // Row 2: طلب مهلة | تفاوض | تم توقيع العقد
        Row(
          children: row2.map(buildStageButton).toList(),
        ),
        const SizedBox(height: 8),

        // Row 3: رفض | غير مؤهل
        Row(
          children: [
            buildStageButton(row3[0]),
            buildStageButton(row3[1]),
            const Spacer(),
          ],
        ),
      ],
    );
  }

  // Figma Frame 7 & Frame 2085664369: Bottom Actions
  Widget _buildBottomBar(
    BuildContext context,
    StoreVisitsController controller,
    StoreVisitModel currentVisit,
    bool isContract, {
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color darkText,
    required Color subText,
    required Color inputFill,
  }) {
    if (!_isEditable) {
      final hasSignedContract = currentVisit.contractSignaturePath != null ||
          currentVisit.pipelineStep == StorePipelineStep.contractSigned;

      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          border: Border(top: BorderSide(color: borderColor, width: 1)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasSignedContract) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Get.to(
                        () => ContractSigningScreen(visit: currentVisit)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'contract_details'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _isEditable = true;
                    });
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'edit_and_save_data'.tr,
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Get.back(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFF252B37)
                        : const Color(0xFFF3F4F6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'done_back_to_visits'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: darkText,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16, top: 6),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Action Buttons Row: تواصل مع الإدارة + التقرير السري للمشرف (Figma 9700:28220)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () => Get.to(() => const ChatScreen()),
                      icon: SvgPicture.asset(
                        'assets/image/figma_summary_call.svg',
                        width: 20,
                        height: 20,
                        colorFilter: ColorFilter.mode(
                          isDark ? Colors.white : const Color(0xFF43474F),
                          BlendMode.srcIn,
                        ),
                      ),
                      label: Text(
                        'chat_with_admin_btn'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF43474F),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF252B37)
                            : const Color(0xFFF6F6F6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => _showConfidentialReportBottomSheet(
                        context,
                        controller,
                        currentVisit,
                        isDark: isDark,
                        cardBg: cardBg,
                        darkText: darkText,
                        inputFill: inputFill,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF252B37)
                            : const Color(0xFFF6F6F6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        'supervisor_confidential_report_btn'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF43474F),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Frame 2085664369: متابعة لنتيجة الزيارة
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () async {
                  final enteredCr = controller.crNumberController.text.trim();
                  final cleanCr = enteredCr.replaceAll(RegExp(r'\D'), '');

                  // The CR is only actually required when the outcome is a
                  // signed contract (it's what prevents a duplicate contract
                  // on the same commercial registration). For every other
                  // outcome it's optional -- skip straight past validation
                  // if the marketer didn't type anything.
                  final bool crRefused = !isContract && controller.crRefused;
                  if (crRefused) {
                    if (controller.crRefusedReasonController.text.trim().length < 3) {
                      showCustomSnackBar('cr_refused_reason_required'.tr, isError: true);
                      return;
                    }
                  } else if (!isContract &&
                      cleanCr.isEmpty &&
                      controller.selectedPipelineStep != StorePipelineStep.notMet) {
                    // Every documented visit needs either the CR or an explicit,
                    // reasoned refusal -- never a silently empty field.
                    showCustomSnackBar('cr_or_refusal_required'.tr, isError: true, showDuration: 4);
                    return;
                  }

                  if (!crRefused && (isContract || cleanCr.isNotEmpty)) {
                    if (cleanCr.isEmpty) {
                      showCustomSnackBar(
                          'please_enter_or_scan_cr_to_continue'.tr,
                          isError: true);
                      return;
                    }

                    if (cleanCr.length != 10) {
                      showCustomSnackBar(
                          'cr_number_must_be_10_digits'.tr,
                          isError: true);
                      return;
                    }

                    if (VisitDataValidator.isFakeSequence(cleanCr)) {
                      showCustomSnackBar(
                          'cr_number_fake_sequence'.tr,
                          isError: true);
                      return;
                    }

                    if (controller.isVerifyingCr) {
                      showCustomSnackBar(
                          'verifying_cr_please_wait'.tr,
                          isError: false);
                      return;
                    }

                    // If not yet verified for this 10-digit number, perform verification now
                    if (controller.crVerificationResult == null) {
                      final isOk =
                          await controller.verifyCommercialRegister(cleanCr);
                      if (!isOk) return;
                    }

                    // Final check on verification result
                    final bool isValid = controller
                                .crVerificationResult?['is_valid'] ==
                            true &&
                        controller
                                .crVerificationResult?['is_already_registered'] !=
                            true;

                    if (!isValid) {
                      final msg = controller.crVerificationResult?['message']
                              ?.toString() ??
                          'cr_invalid_or_already_registered'.tr;
                      showCustomSnackBar(msg, isError: true, showDuration: 4);
                      return;
                    }
                  }

                  // Mandatory contact person + Saudi mobile (mirrors the backend).
                  // When the owner wasn't met, the decision maker's details
                  // are accepted instead of the manager's.
                  final managerName = controller.managerNameController.text.trim();
                  final bool contactRefused = controller.contactRefused;
                  if (contactRefused && controller.visitNotesController.text.trim().length < 5) {
                    showCustomSnackBar('contact_refused_notes_required'.tr, isError: true, showDuration: 4);
                    return;
                  }
                  final bool hasManager = managerName.isNotEmpty &&
                      VisitDataValidator.isValidSaudiMobile(controller.phoneController.text);
                  if (contactRefused) {
                    // documented in the visit notes above
                  } else if (controller.selectedPipelineStep == StorePipelineStep.notMet) {
                    final bool hasDecisionMaker =
                        controller.decisionMakerNameController.text.trim().isNotEmpty &&
                            VisitDataValidator.isValidSaudiMobile(controller.decisionMakerPhoneController.text);
                    if (!hasManager && !hasDecisionMaker) {
                      showCustomSnackBar(
                          'visit_contact_or_decision_maker_required'.tr,
                          isError: true, showDuration: 4);
                      return;
                    }
                  } else {
                    if (managerName.isEmpty) {
                      showCustomSnackBar('visit_manager_name_required'.tr, isError: true);
                      return;
                    }
                    if (!VisitDataValidator.isValidSaudiMobile(controller.phoneController.text)) {
                      showCustomSnackBar('visit_saudi_mobile_required'.tr, isError: true);
                      return;
                    }
                  }

                  // Save all current form fields to the active visit model
                  final updatedVisit = currentVisit.copyWith(
                    openingsCount:
                        int.tryParse(controller.openingsController.text) ??
                            currentVisit.openingsCount,
                    crNumber: crRefused ? '' : cleanCr,
                    crRefused: crRefused,
                    crRefusedReason: crRefused ? controller.crRefusedReasonController.text.trim() : '',
                    managerName: controller.managerNameController.text,
                    phone: controller.phoneController.text,
                    pipelineStep: controller.selectedPipelineStep,
                    interestStatus: controller.selectedInterestStatus,
                    nextFollowUpCommitments:
                        controller.commitmentsController.text,
                    obstaclesNotes: controller.obstaclesController.text,
                    closingReason: controller.selectedPipelineStep ==
                            StorePipelineStep.notMet
                        ? controller.reasonNotMetController.text
                        : (controller.selectedPipelineStep ==
                                StorePipelineStep.rejected
                            ? controller.reasonRejectedController.text
                            : controller.reasonDisqualifiedController.text),
                  );

                  final isTerminalNegative =
                      controller.selectedPipelineStep ==
                              StorePipelineStep.rejected ||
                          controller.selectedPipelineStep ==
                              StorePipelineStep.notQualified;

                  if (isContract) {
                    Get.to(() => ContractSigningScreen(visit: updatedVisit));
                  } else if (isTerminalNegative) {
                    Get.to(() => SubmitVisitSummaryScreen(
                          visit: updatedVisit,
                          cameDirectlyFromSummary: true,
                        ));
                  } else {
                    Get.to(() => FollowUpTaskScreen(visit: updatedVisit));
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryGreen,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(
                  'follow_up_to_visit_result_btn'.tr,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Figma Frame 8937:108513: تقرير سري BottomSheet
  void _showConfidentialReportBottomSheet(
    BuildContext context,
    StoreVisitsController controller,
    StoreVisitModel visit, {
    required bool isDark,
    required Color cardBg,
    required Color darkText,
    required Color inputFill,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final bool hasContent = controller.confidentialNotesController.text
                    .trim()
                    .isNotEmpty ||
                controller.confidentialTitleController.text.trim().isNotEmpty;

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sheet Drag Handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF374151)
                              : const Color(0xFFE5E7EB),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Title: تقرير سري
                    Text(
                      'confidential_report_title'.tr,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: darkText,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Subtitle: Store Name
                    Text(
                      visit.storeName.isNotEmpty ? visit.storeName : '',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: darkText,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // 1. Label: عنوان التقرير
                    Text(
                      'report_title_label'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: darkText,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      decoration: BoxDecoration(
                        color: inputFill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TextField(
                        controller: controller.confidentialTitleController,
                        onChanged: (_) => setModalState(() {}),
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: darkText,
                        ),
                        decoration: InputDecoration(
                          hintText: 'report_title_hint'.tr,
                          hintStyle: const TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF707784),
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 2. Label: الملاحظات السرية
                    Text(
                      'confidential_notes_label'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: darkText,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      height: 110,
                      decoration: BoxDecoration(
                        color: inputFill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TextField(
                        controller: controller.confidentialNotesController,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        onChanged: (_) => setModalState(() {}),
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: darkText,
                        ),
                        decoration: InputDecoration(
                          hintText: 'confidential_notes_hint'.tr,
                          hintStyle: const TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF707784),
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.all(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Action Button: إرسال التقرير السري
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Get.snackbar(
                            'supervisor_confidential_report_btn'.tr,
                            'report_sent_success'.tr,
                            snackPosition: SnackPosition.BOTTOM,
                            backgroundColor: _primaryGreen,
                            colorText: Colors.white,
                            margin: const EdgeInsets.all(16),
                            borderRadius: 12,
                            icon: const Icon(Icons.check_circle_outline,
                                color: Colors.white),
                            duration: const Duration(seconds: 3),
                          );
                          _syncInputsToController(controller);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: hasContent
                              ? _primaryGreen
                              : (isDark
                                  ? const Color(0xFF252B37)
                                  : const Color(0xFFE2E4E6)),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'send_confidential_report_btn'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: hasContent
                                ? Colors.white
                                : const Color(0xFF555555),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Figma Frame: مؤقت الزيارة مع العداد الدائري وبادج الحالة
  Widget _buildLiveTimerCard({
    required StoreVisitsController controller,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color darkText,
    required Color subText,
  }) {
    final isExtended = controller.isAutoExtended;
    final remainingMin = controller.remainingMinutes;
    final isCritical = controller.remainingVisitSeconds <= 0;
    final totalLimitSec = controller.maxVisitMinutes * 60;
    final elapsedSec = controller.elapsedVisitSeconds;
    final progress = (elapsedSec / totalLimitSec).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'visit_timer_title'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: darkText,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                blurRadius: 5,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Circular Timer (100x100) on start/right (Figma 9689:27676)
              SizedBox(
                width: 96,
                height: 96,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: CircularProgressIndicator(
                        value: 1.0,
                        strokeWidth: 7,
                        color: isDark
                            ? const Color(0xFF2B3240)
                            : const Color(0xFFE5E7EB),
                      ),
                    ),
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 7,
                        color: isCritical
                            ? const Color(0xFFD2272F)
                            : (isExtended
                                ? const Color(0xFF3B82F6)
                                : _primaryGreen),
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          controller.formattedVisitTime,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: darkText,
                            height: 1.15,
                          ),
                        ),
                        Text(
                          'elapsed_label'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 9,
                            color: isDark
                                ? const Color(0xFF9CA3AF)
                                : const Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Status Badge & Auto Extend Subtitle (Figma 9689:27693)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isCritical
                            ? (isDark
                                ? const Color(0xFF4C1D24)
                                : const Color(0xFFFBE3E1))
                            : (isExtended
                                ? _primaryGreen.withValues(alpha: 0.15)
                                : (isDark
                                    ? const Color(0xFF252B37)
                                    : const Color(0xFFEBFEEB))),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isCritical
                            ? 'max_visit_time_exceeded'.tr
                            : (isExtended
                                ? 'auto_visit_extension_success'.tr
                                : '${'remaining_visit_time'.tr} $remainingMin ${'minute_unit'.tr}'),
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isCritical
                              ? const Color(0xFFD2272F)
                              : (isExtended
                                  ? _primaryGreen
                                  : const Color(0xFF30913F)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'auto_extension_hint'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? const Color(0xFF9CA3AF)
                            : const Color(0xFF707784),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
