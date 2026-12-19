import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import '../../../../common/controllers/theme_controller.dart';
import '../../../../common/widgets/custom_snackbar.dart';
import '../controllers/store_visits_controller.dart';
import 'branch_location_picker_screen.dart';
import '../models/not_closing_reason.dart';
import '../models/store_visit_model.dart';
import '../widgets/cr_scanner_dialog.dart';
import '../widgets/merchant_promo_library_bottom_sheet.dart';
import 'contract_signing_screen.dart';
import 'follow_up_task_screen.dart';
import 'submit_visit_summary_screen.dart';
import '../widgets/decision_maker_card_widget.dart';
import '../widgets/store_contacts_section_widget.dart';
import '../../../chat/screens/chat_screen.dart';

class VisitSummaryScreen extends StatefulWidget {
  final StoreVisitModel visit;
  final bool isReadOnly;
  final bool preserveControllerState;

  const VisitSummaryScreen({
    super.key,
    required this.visit,
    this.isReadOnly = false,
    this.preserveControllerState = false,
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
        Get.find<StoreVisitsController>().loadNotClosingReasons();
        final controller = Get.find<StoreVisitsController>();
        if (!widget.preserveControllerState) {
          controller.storeNameController.text = widget.visit.storeName;
          controller.managerNameController.text = widget.visit.managerName;
          controller.phoneController.text = widget.visit.phone;
          controller.resetContactRefused();
          controller.openingsController.text =
              widget.visit.openingsCount.toString();
          controller.crNumberController.text = widget.visit.crNumber;
          controller.clearCrVerification();
          final initialCr = widget.visit.crNumber.replaceAll(RegExp(r'\D'), '');
          if (initialCr.length == 10) {
            controller.verifyCommercialRegister(initialCr);
          }
          final sId = widget.visit.storeId ?? int.tryParse(widget.visit.id) ?? 0;
          if (sId > 0) {
            controller.loadStoreContacts(sId);
          }
          controller.commitmentsController.text =
              widget.visit.nextFollowUpCommitments ?? '';
          controller.confidentialNotesController.text =
              widget.visit.confidentialNotes ?? '';
        }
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
          controller.reasonNotMetController.text = widget.visit.closingReason!;
          controller.reasonRejectedController.text =
              widget.visit.closingReason!;
          controller.reasonDisqualifiedController.text =
              widget.visit.closingReason!;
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
                    const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 28),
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

                    // 1. بيانات المحل (Figma 9688:27521)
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
                          onChanged: (val) {
                            final parsed = int.tryParse(val.trim()) ?? 1;
                            if (parsed > 1 && controller.visitBranches.isEmpty) {
                              controller.addVisitBranch();
                            }
                            setState(() {});
                            _syncInputsToController(controller);
                          },
                          darkText: darkText,
                          inputFill: inputFill,
                          isDark: isDark,
                        ),
                        // [R10] Multi-Branch Section matching Figma 9688:27514 (node 10045:30300)
                        if ((int.tryParse(controller.openingsController.text.trim()) ??
                                currentVisit.openingsCount) >
                            1) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? borderColor
                                    : const Color(0xFFF6F5F8),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Header: الفروع (التاجر متعدد الفروع) | + إضافة فرع
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'branches_section_title'.tr,
                                        style: TextStyle(
                                          fontFamily: 'Tajawal',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: darkText,
                                        ),
                                      ),
                                    ),
                                    if (_isEditable)
                                      InkWell(
                                        onTap: controller.addVisitBranch,
                                        borderRadius: BorderRadius.circular(24),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(24),
                                            border: Border.all(
                                              color: _primaryGreen,
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SvgPicture.asset(
                                                'assets/image/figma_visit_summary/add_circle.svg',
                                                width: 16,
                                                height: 16,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'add_branch_btn'.tr,
                                                style: const TextStyle(
                                                  fontFamily: 'Tajawal',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: _primaryGreen,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (controller.visitBranches.isEmpty) ...[
                                  const SizedBox(height: 8),
                                  Builder(
                                    builder: (_) {
                                      WidgetsBinding.instance.addPostFrameCallback((_) {
                                        if (controller.visitBranches.isEmpty) {
                                          controller.addVisitBranch();
                                        }
                                      });
                                      return const SizedBox.shrink();
                                    },
                                  ),
                                ],
                                ...controller.visitBranches.asMap().entries.map((entry) {
                                  final idx = entry.key;
                                  final branch = entry.value;
                                  final hasCoords = branch.latitude != null &&
                                      branch.longitude != null;
                                  final inZone = branch.isInSpecialistZone;

                                  return Padding(
                                    padding: EdgeInsets.only(
                                      top: idx == 0 ? 10 : 14,
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        if (idx > 0) ...[
                                          Divider(color: borderColor, height: 16),
                                        ],
                                        // Label: اسم الفرع 2 (branch #1 is the main visited store)
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              '${'branch_name_label'.tr}  ${idx + 2}',
                                              style: TextStyle(
                                                fontFamily: 'Tajawal',
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                                color: darkText,
                                              ),
                                            ),
                                            if (_isEditable &&
                                                controller.visitBranches.length > 1)
                                              InkWell(
                                                onTap: () => controller
                                                    .removeVisitBranch(idx),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(4),
                                                  child: const Icon(
                                                    Icons.delete_outline,
                                                    color: Color(0xFFDC2626),
                                                    size: 18,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          height: 52,
                                          decoration: BoxDecoration(
                                            color: inputFill,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12),
                                          alignment: Alignment.center,
                                          child: TextFormField(
                                            initialValue: branch.branchName,
                                            readOnly: !_isEditable,
                                            onChanged: (val) =>
                                                branch.branchName = val,
                                            style: TextStyle(
                                              fontFamily: 'Tajawal',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w400,
                                              color: darkText,
                                            ),
                                            decoration: InputDecoration(
                                              hintText: 'branch_name_hint'.tr,
                                              hintStyle: TextStyle(
                                                fontFamily: 'Tajawal',
                                                fontSize: 13,
                                                color: isDark
                                                    ? const Color(0xFF6B7280)
                                                    : const Color(0xFF9CA3AF),
                                              ),
                                              border: InputBorder.none,
                                              isDense: true,
                                              contentPadding: EdgeInsets.zero,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        // Figma 10043:30298: الفرع تحت إشراف نفس المتجر
                                        InkWell(
                                          onTap: !_isEditable
                                              ? null
                                              : () {
                                                  setState(() {
                                                    branch.underSameStoreSupervision =
                                                        !branch
                                                            .underSameStoreSupervision;
                                                  });
                                                  _syncInputsToController(
                                                      controller);
                                                },
                                          borderRadius: BorderRadius.circular(8),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 4),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    'branch_same_store_supervision'
                                                        .tr,
                                                    style: TextStyle(
                                                      fontFamily: 'Tajawal',
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w500,
                                                      color: darkText,
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  width: 20,
                                                  height: 20,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: branch
                                                              .underSameStoreSupervision
                                                          ? darkText
                                                          : (isDark
                                                              ? const Color(
                                                                  0xFF6B7280)
                                                              : const Color(
                                                                  0xFF9CA3AF)),
                                                      width: branch
                                                              .underSameStoreSupervision
                                                          ? 5.5
                                                          : 1.8,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        // Figma 10043:8896: حدد موقع المتجر (Solid Green Button)
                                        if (_isEditable)
                                          SizedBox(
                                            height: 42,
                                            child: ElevatedButton(
                                              onPressed: () async {
                                                final res = await Get.to<
                                                    Map<String, dynamic>>(
                                                  () => BranchLocationPickerScreen(
                                                    initialLat: branch.latitude ??
                                                        currentVisit.latitude ??
                                                        24.7136,
                                                    initialLng: branch.longitude ??
                                                        currentVisit.longitude ??
                                                        46.6753,
                                                  ),
                                                );
                                                if (res != null &&
                                                    res['latitude'] != null &&
                                                    res['longitude'] != null) {
                                                  await controller
                                                      .setBranchLocationAndCheckZone(
                                                    idx,
                                                    (res['latitude'] as num)
                                                        .toDouble(),
                                                    (res['longitude'] as num)
                                                        .toDouble(),
                                                  );
                                                }
                                              },
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: _primaryGreen,
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  SvgPicture.asset(
                                                    'assets/image/figma_visit_summary/location_white.svg',
                                                    width: 22,
                                                    height: 22,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: Text(
                                                      hasCoords
                                                          ? '${'branch_change_location_btn'.tr} (${branch.latitude!.toStringAsFixed(4)}, ${branch.longitude!.toStringAsFixed(4)})'
                                                          : 'pick_store_location_btn'
                                                              .tr,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontFamily: 'Tajawal',
                                                        fontSize: 15,
                                                        fontWeight: FontWeight.w700,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        if (branch.isCheckingZone) ...[
                                          const SizedBox(height: 6),
                                          const LinearProgressIndicator(
                                            color: _primaryGreen,
                                            minHeight: 2,
                                          ),
                                        ] else if (inZone != null) ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: inZone
                                                  ? (isDark
                                                      ? const Color(0xFF143326)
                                                      : const Color(0xFFE9F5EB))
                                                  : (isDark
                                                      ? const Color(0xFF2D2111)
                                                      : const Color(0xFFFFFBEB)),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  inZone
                                                      ? Icons.check_circle_outline
                                                      : Icons.alt_route_rounded,
                                                  size: 15,
                                                  color: inZone
                                                      ? _primaryGreen
                                                      : const Color(0xFFD97706),
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    inZone
                                                        ? 'branch_in_zone_badge'.tr
                                                        : '${'branch_out_zone_badge'.tr}${branch.detectedZoneName != null ? ' (${branch.detectedZoneName})' : ''}',
                                                    style: TextStyle(
                                                      fontFamily: 'Tajawal',
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                      color: inZone
                                                          ? (isDark
                                                              ? const Color(
                                                                  0xFF4ADE80)
                                                              : const Color(
                                                                  0xFF1E5E2A))
                                                          : (isDark
                                                              ? const Color(
                                                                  0xFFFBBF24)
                                                              : const Color(
                                                                  0xFFB45309)),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        // CR Number with Unified OCR Scanner suffix & label
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildInputField(
                              label: 'cr_number'.tr,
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
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: controller.contactRefused
                                ? (isDark ? const Color(0xFF3B280E) : const Color(0xFFFEF3C7))
                                : inputFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: controller.contactRefused
                                  ? const Color(0xFFD97706)
                                  : borderColor,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.person_off_outlined,
                                size: 18,
                                color: controller.contactRefused
                                    ? const Color(0xFFD97706)
                                    : subText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'merchant_refused_contact_data'.tr,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: darkText,
                                  ),
                                ),
                              ),
                              Switch.adaptive(
                                value: controller.contactRefused,
                                activeThumbColor: const Color(0xFFD97706),
                                onChanged: _isEditable
                                    ? (val) => controller.setContactRefused(val)
                                    : null,
                              ),
                            ],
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
                        ] else ...[
                          Text(
                            'merchant_refused_contact_hint'.tr,
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12,
                              color: subText,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildInputField(
                            label: 'merchant_refused_notes_label'.tr,
                            controller: controller.contactRefusedNotesController,
                            hintText: 'merchant_refused_notes_hint'.tr,
                            readOnly: !_isEditable,
                            onChanged: (_) => _syncInputsToController(controller),
                            darkText: darkText,
                            inputFill: inputFill,
                            isDark: isDark,
                          ),
                        ],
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

                    // 3. حالة الاهتمام (Figma 9688:27551 — title inside card)
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        Text(
                          'interest_status_title'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: darkText,
                          ),
                        ),
                        const SizedBox(height: 10),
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

                    // 4. مرحلة البيع (Figma 9688:27566 — title & subtitle inside card)
                    _buildCardContainer(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        Text(
                          'sales_stage_title'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: darkText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'sales_stage_subtitle'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 11,
                            color: subText,
                          ),
                        ),
                        const SizedBox(height: 12),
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

                    const SizedBox(height: 16),

                    // 6. Bottom Action Buttons in scroll content (Figma 9713:48210)
                    _buildBottomBar(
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
                  ],
                ),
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
                Transform.rotate(
                  angle: _isObstaclesDropdownOpen ? 0 : 3.14159265,
                  child: SvgPicture.asset(
                    'assets/image/figma_visit_summary/arrow_up.svg',
                    width: 16,
                    height: 16,
                    colorFilter: ColorFilter.mode(
                      isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
                      BlendMode.srcIn,
                    ),
                  ),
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
              children: controller.dynamicNotClosingReasons.map((reason) {
                final isEn = (Get.locale?.languageCode ?? 'ar') == 'en';
                final reasonTitle = reason.localizedTitle(isEn);
                final isCurrent =
                    controller.selectedClosingReason == reason.code ||
                        selected == reasonTitle ||
                        selected == reason.titleAr;
                final isLast = reason.code == controller.dynamicNotClosingReasons.last.code;
                return InkWell(
                  onTap: () {
                    setState(() {
                      controller.setSelectedDynamicReason(reason);
                      _isObstaclesDropdownOpen = false;
                    });
                    _syncInputsToController(controller);
                  },
                  borderRadius: BorderRadius.vertical(
                    top: reason.code == controller.dynamicNotClosingReasons.first.code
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
                            reasonTitle,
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

        // Dynamic Admin Helper Headline Card
        if (controller.activeDynamicReason != null &&
            controller.activeDynamicReason!.localizedHeadline(
                    (Get.locale?.languageCode ?? 'ar') == 'en') !=
                null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2D2111) : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? const Color(0xFF5C4018) : const Color(0xFFFDE68A),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 18,
                  color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'reason_helper_headline_title'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        controller.activeDynamicReason!.localizedHeadline(
                                (Get.locale?.languageCode ?? 'ar') == 'en') ??
                            '',
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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

        // [R09] Exclusive contract with competitor app: optional app name + expiry date + auto follow-up note
        if (controller.selectedNotClosingReason == NotClosingReason.exclusiveOtherApp ||
            controller.selectedClosingReason == 'exclusive_other_app') ...[
          const SizedBox(height: 12),
          _buildInputField(
            label: 'exclusive_competitor_app_label'.tr,
            controller: controller.exclusiveCompetitorAppController,
            hintText: 'exclusive_competitor_app_hint'.tr,
            readOnly: !_isEditable,
            onChanged: (_) => _syncInputsToController(controller),
            darkText: darkText,
            inputFill: inputFill,
            isDark: isDark,
          ),
          const SizedBox(height: 10),
          Text(
            'exclusive_contract_ends_at_label'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: darkText,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: !_isEditable
                ? null
                : () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: controller.exclusiveContractEndsAt ??
                          now.add(const Duration(days: 60)),
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 365 * 5)),
                    );
                    if (picked != null) {
                      controller.setExclusiveContractEndsAt(picked);
                    }
                  },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: inputFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE5E9E5),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    controller.exclusiveContractEndsAt != null
                        ? '${controller.exclusiveContractEndsAt!.year}-${controller.exclusiveContractEndsAt!.month.toString().padLeft(2, '0')}-${controller.exclusiveContractEndsAt!.day.toString().padLeft(2, '0')}'
                        : 'exclusive_contract_ends_at_hint'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      color: controller.exclusiveContractEndsAt != null
                          ? darkText
                          : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF9CA3AF)),
                    ),
                  ),
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: _primaryGreen,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF143326) : const Color(0xFFE9F5EB),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_available_outlined, size: 16, color: _primaryGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'exclusive_auto_followup_note'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFFBBF7D0) : const Color(0xFF1E5E2A),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // [R09] OTP / Nafath fear: suggest showing visual explanation (R23)
        if (controller.selectedNotClosingReason == NotClosingReason.otpNafathFear ||
            controller.selectedClosingReason == 'otp_nafath_fear') ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF172554) : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? const Color(0xFF1E40AF) : const Color(0xFFBFDBFE),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 18,
                  color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'otp_nafath_visual_tip_title'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E40AF),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'otp_nafath_visual_tip_body'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 11,
                          color: isDark ? const Color(0xFFBFDBFE) : const Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],

        // [R09] No credit sales: clarify Qidha vs Shella distinction
        if (controller.selectedNotClosingReason == NotClosingReason.noCreditSales ||
            controller.selectedClosingReason == 'no_credit_sales') ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2D2111) : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? const Color(0xFF5C4018) : const Color(0xFFFDE6B8),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'no_credit_sales_note'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                step.localizedLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                  color: textCol,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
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

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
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

            // Frame 2085664369: متابعة لنتيجة الزيارة — disabled until 3 mandatory fields are met (Ali 10324:33062)
            Builder(builder: (_) {
              final bool hasInsidePhoto =
                  (controller.insideImagePath?.trim().isNotEmpty ?? false) ||
                      (currentVisit.insideImagePath?.trim().isNotEmpty ?? false);
              final bool hasContactOrRefusal = controller.contactRefused
                  ? (controller.contactRefusedNotesController.text.trim().length >= 5 ||
                      controller.obstaclesController.text.trim().length >= 5)
                  : (controller.managerNameController.text.trim().isNotEmpty &&
                      controller.phoneController.text.trim().isNotEmpty);
              final bool canFinishVisit = hasInsidePhoto && hasContactOrRefusal;
              return SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: !canFinishVisit ? null : () async {
                  final enteredCr = controller.crNumberController.text.trim();
                  final cleanCr = enteredCr.replaceAll(RegExp(r'\D'), '');
                  final isContractSigned = controller.selectedPipelineStep ==
                      StorePipelineStep.contractSigned;

                  // Mandatory refusal reason when merchant refuses to share contact data
                  if (controller.contactRefused) {
                    final refusalNotes = controller.contactRefusedNotesController.text.trim().isNotEmpty
                        ? controller.contactRefusedNotesController.text.trim()
                        : controller.obstaclesController.text.trim();
                    if (refusalNotes.length < 5) {
                      showCustomSnackBar(
                        'merchant_refused_notes_required'.tr,
                        isError: true,
                      );
                      return;
                    }
                  }

                  // CR is optional for opening/closing non-contract visits; required only for signed contracts
                  if (isContractSigned && cleanCr.isEmpty) {
                    showCustomSnackBar(
                        'please_enter_or_scan_cr_to_continue'.tr,
                        isError: true);
                    return;
                  }

                  if (cleanCr.isNotEmpty) {
                    if (cleanCr.length != 10) {
                      showCustomSnackBar(
                          'cr_number_must_be_10_digits'.tr,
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
                        controller.crVerificationResult?[
                                'is_already_registered'] !=
                            true;

                    if (!isValid) {
                      final msg = controller.crVerificationResult?['message']
                              ?.toString() ??
                          'cr_invalid_or_already_registered'.tr;
                      showCustomSnackBar(msg, isError: true, showDuration: 4);
                      return;
                    }
                  }

                  // Save all current form fields to the active visit model
                  final updatedVisit = currentVisit.copyWith(
                    openingsCount:
                        int.tryParse(controller.openingsController.text) ??
                            currentVisit.openingsCount,
                    crNumber: cleanCr,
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
            );
            }),
          ],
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
