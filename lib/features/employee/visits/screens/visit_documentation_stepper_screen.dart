import 'dart:io';

import 'package:camera/camera.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import '../../../chat/screens/chat_screen.dart';
import '../controllers/store_visits_controller.dart';
import '../models/store_visit_model.dart';
import '../widgets/add_store_contact_sheet.dart';
import 'visit_summary_screen.dart';

/// Unified Post-Visit Documentation Stepper matching Figma Section `10358:47526`:
/// - Step 1 (`10324:36352` / `10328:48538` / `10328:48564` / `10328:48619`): صورة داخل المتجر (Live Front CameraPreview)
/// - Step 2 (`10324:36523`): بيانات المحل (عدد الفتحات، الفروع المتعددة + تحديد الموقع، السجل التجاري الاختياري)
/// - Step 3 (`10324:36767` + `9699:6272`): بيانات المسؤول + خيار رفض البيانات + جهات اتصال المتجر والتدريب
class VisitDocumentationStepperScreen extends StatefulWidget {
  final StoreVisitModel visit;

  const VisitDocumentationStepperScreen({
    super.key,
    required this.visit,
  });

  @override
  State<VisitDocumentationStepperScreen> createState() =>
      _VisitDocumentationStepperScreenState();
}

class _VisitDocumentationStepperScreenState
    extends State<VisitDocumentationStepperScreen> {
  static const Color _green = Color(0xFF30913F);
  static const Color _greenSoftBg = Color(0xFFE8FCEB);
  static const Color _greenSoftBorder = Color(0xFFC6F2CD);
  static const Color _headlineLight = Color(0xFF111B18);
  static const Color _bodyGray = Color(0xFF6B7280);
  static const Color _cardGray = Color(0xFFF6F5F8);
  static const Color _btnSecondary = Color(0xFFF6F6F6);

  int _currentStep = 1; // 1: Inside Photo, 2: Store Data, 3: Manager Data
  bool _inCameraMode = false;
  bool _inPhotoReview = false;

  CameraController? _cameraCtrl;
  bool _cameraInitializing = false;
  bool _cameraUnavailable = false;
  bool _takingPicture = false;
  File? _pendingPhoto;

  @override
  void initState() {
    super.initState();
    final controller = Get.find<StoreVisitsController>();
    if (widget.visit.storeId != null && widget.visit.storeId! > 0) {
      controller.loadStoreContacts(widget.visit.storeId!);
    }
  }

  @override
  void dispose() {
    _disposeCamera();
    super.dispose();
  }

  Future<void> _disposeCamera() async {
    final ctrl = _cameraCtrl;
    _cameraCtrl = null;
    if (ctrl != null) {
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
  }

  Future<void> _openFrontCamera() async {
    setState(() {
      _inCameraMode = true;
      _inPhotoReview = false;
      _cameraInitializing = true;
      _cameraUnavailable = false;
    });
    await _disposeCamera();
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraInitializing = false;
          _cameraUnavailable = true;
        });
        return;
      }
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(
        front,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await ctrl.initialize();
      if (!mounted || !_inCameraMode) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _cameraCtrl = ctrl;
        _cameraInitializing = false;
        _cameraUnavailable = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraUnavailable = true;
      });
    }
  }

  Future<void> _takeLiveInsidePhoto() async {
    if (_takingPicture) return;
    setState(() => _takingPicture = true);
    try {
      if (_cameraCtrl != null && _cameraCtrl!.value.isInitialized) {
        final xfile = await _cameraCtrl!.takePicture();
        await _disposeCamera();
        if (!mounted) return;
        setState(() {
          _pendingPhoto = File(xfile.path);
          _takingPicture = false;
          _inCameraMode = false;
          _inPhotoReview = true;
        });
        return;
      }
      if (kDebugMode) {
        final devFile = File('/sdcard/Pictures/storefront_test.png');
        if (devFile.existsSync()) {
          if (!mounted) return;
          setState(() {
            _pendingPhoto = devFile;
            _takingPicture = false;
            _inCameraMode = false;
            _inPhotoReview = true;
          });
          return;
        }
      }
      if (!mounted) return;
      setState(() => _takingPicture = false);
      Get.snackbar('', 'front_camera_unavailable_error'.tr,
          snackPosition: SnackPosition.BOTTOM);
    } catch (_) {
      if (!mounted) return;
      setState(() => _takingPicture = false);
      Get.snackbar('', 'front_camera_unavailable_error'.tr,
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _confirmInsidePhoto() {
    if (_pendingPhoto != null) {
      Get.find<StoreVisitsController>()
          .setInsideImageFromCamera(_pendingPhoto!.path);
    }
    setState(() {
      _inPhotoReview = false;
      _inCameraMode = false;
    });
  }

  Future<void> _pinBranchLocation(
      StoreVisitsController controller, int index) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        Get.snackbar('', 'gps_service_disabled_title'.tr,
            snackPosition: SnackPosition.BOTTOM);
        return;
      }
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        Get.snackbar('', 'location_inaccurate_title'.tr,
            snackPosition: SnackPosition.BOTTOM);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      await controller.setBranchLocationAndCheckZone(
          index, pos.latitude, pos.longitude);
      if (!mounted) return;
      Get.snackbar('', 'branch_location_pinned'.tr,
          snackPosition: SnackPosition.BOTTOM);
    } catch (_) {
      if (!mounted) return;
      Get.snackbar('', 'location_inaccurate_title'.tr,
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _contactManagement() {
    Get.to(() => const ChatScreen());
  }

  void _showConfidentialReportSheet(StoreVisitsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? Theme.of(context).cardColor : Colors.white;
    final headlineColor = isDark ? Colors.white : _headlineLight;
    final inputBg = isDark ? Colors.white10 : _cardGray;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text(
                    'confidential_report_btn'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: headlineColor,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: controller.confidentialNotesController,
                    maxLines: 4,
                    onChanged: (_) => controller.registerActivity(),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 14,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'confidential_report_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: isDark ? Colors.white54 : _bodyGray,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: () {
                      controller.update();
                      Navigator.of(ctx).pop();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'save_note_btn'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _canProceed(StoreVisitsController controller) {
    if (_currentStep == 1) {
      final path = controller.insideImagePath ?? widget.visit.insideImagePath;
      return path != null && path.trim().isNotEmpty;
    }
    if (_currentStep == 2) {
      return true; // CR & branches are optional per Ali's approved policy
    }
    if (_currentStep == 3) {
      if (controller.contactRefused) {
        return controller.contactRefusedNotesController.text.trim().length >= 5;
      }
      return controller.managerNameController.text.trim().isNotEmpty &&
          controller.phoneController.text.trim().length >= 8;
    }
    return true;
  }

  void _handleNext(StoreVisitsController controller) {
    if (!_canProceed(controller)) return;
    if (_currentStep < 3) {
      setState(() => _currentStep++);
      controller.registerActivity();
    } else {
      final parsedOpenings =
          int.tryParse(controller.openingsController.text.trim());
      final updatedVisit = widget.visit.copyWith(
        openingsCount:
            (parsedOpenings != null && parsedOpenings > 0) ? parsedOpenings : widget.visit.openingsCount,
        crNumber: controller.crNumberController.text.trim(),
        managerName: controller.contactRefused
            ? ''
            : controller.managerNameController.text.trim(),
        phone: controller.contactRefused
            ? ''
            : controller.phoneController.text.trim(),
        insideImagePath:
            controller.insideImagePath ?? widget.visit.insideImagePath,
        confidentialNotes: controller.confidentialNotesController.text.trim(),
      );
      Get.to(() => VisitSummaryScreen(
            visit: updatedVisit,
            isReadOnly: false,
            preserveControllerState: true,
          ));
    }
  }

  void _handleBack() {
    if (_inPhotoReview) {
      _openFrontCamera();
    } else if (_inCameraMode) {
      _disposeCamera();
      setState(() => _inCameraMode = false);
    } else if (_currentStep > 1) {
      setState(() => _currentStep--);
    } else {
      Get.back();
    }
  }

  String _formatElapsed(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_inCameraMode) return _buildFrontCameraScreen();
    if (_inPhotoReview) return _buildPhotoReviewScreen();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? Theme.of(context).scaffoldBackgroundColor : Colors.white;
    final headlineColor = isDark ? Colors.white : _headlineLight;

    return PopScope(
      canPop: _currentStep == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: GetBuilder<StoreVisitsController>(
        builder: (controller) {
          final isCritical = controller.remainingVisitSeconds <= 0;
          final isNearEnd = !isCritical && controller.remainingMinutes <= 3;
          final timerBg = isCritical
              ? (isDark
                  ? const Color(0xFFDC2626).withValues(alpha: 0.2)
                  : const Color(0xFFFFF1F1))
              : isNearEnd
                  ? (isDark
                      ? const Color(0xFFD97706).withValues(alpha: 0.2)
                      : const Color(0xFFFFF8E8))
                  : (isDark
                      ? _green.withValues(alpha: 0.2)
                      : _greenSoftBg);
          final timerBorder = isCritical
              ? const Color(0xFFFCA5A5)
              : isNearEnd
                  ? const Color(0xFFFCD34D)
                  : (isDark ? _green.withValues(alpha: 0.4) : _greenSoftBorder);

          return Scaffold(
            backgroundColor: bg,
            appBar: AppBar(
              backgroundColor: bg,
              elevation: 0,
              scrolledUnderElevation: 0,
              centerTitle: true,
              automaticallyImplyLeading: false,
              leading: IconButton(
                onPressed: _handleBack,
                icon: Icon(Icons.chevron_left_rounded,
                    size: 28, color: headlineColor),
              ),
              title: Text(
                'doc_and_fill_data_btn'.tr,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: headlineColor,
                ),
              ),
            ),
            body: SafeArea(
              child: Column(
                children: [
                  _buildSixStepDots(_currentStep, isDark),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: timerBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: timerBorder, width: 1),
                    ),
                    child: Text(
                      _formatElapsed(controller.elapsedVisitSeconds),
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: headlineColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _currentStep == 1
                        ? _buildStep1InsidePhoto(
                            controller, isDark, headlineColor)
                        : _currentStep == 2
                            ? _buildStep2StoreData(
                                controller, isDark, headlineColor)
                            : _buildStep3ManagerData(
                                controller, isDark, headlineColor),
                  ),
                  _buildStickyFooter(controller, isDark, headlineColor),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 6-segment StepDots matching Figma Section `10358:47526` (`w: 22, h: 4, gap: 7`).
  Widget _buildSixStepDots(int activeCount, bool isDark) {
    final inactiveColor = isDark ? Colors.white12 : const Color(0xFFE5E7EB);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10, left: 16, right: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(6, (index) {
          final isActive = index < activeCount;
          return Container(
            width: 22,
            height: 4,
            margin: const EdgeInsets.symmetric(horizontal: 3.5),
            decoration: BoxDecoration(
              color: isActive ? _green : inactiveColor,
              borderRadius: BorderRadius.circular(999),
            ),
          );
        }),
      ),
    );
  }

  /// Step 1 — Figma `10324:36352` (empty) & `10328:48619` (captured).
  Widget _buildStep1InsidePhoto(
      StoreVisitsController controller, bool isDark, Color headlineColor) {
    final subColor = isDark ? Colors.white70 : _bodyGray;
    final outerCardBg = isDark ? Theme.of(context).cardColor : _cardGray;
    final dashedFill = isDark ? const Color(0xFF1E2220) : Colors.white;
    final dashedStroke = isDark ? Colors.white24 : const Color(0xFFD9D9D9);
    final photoPath = controller.insideImagePath ?? widget.visit.insideImagePath;
    final isNetworkPhoto =
        photoPath != null && photoPath.trim().startsWith('http');
    final isLocalPhoto = photoPath != null &&
        photoPath.trim().isNotEmpty &&
        !isNetworkPhoto &&
        File(photoPath).existsSync();
    final hasPhoto = isNetworkPhoto || isLocalPhoto;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Text(
            'inside_store_photo_title'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: headlineColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'inside_store_photo_desc'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 13,
              color: subColor,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: outerCardBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                if (hasPhoto)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 182,
                      width: double.infinity,
                      child: isNetworkPhoto
                          ? Image.network(photoPath, fit: BoxFit.cover)
                          : Image.file(File(photoPath), fit: BoxFit.cover),
                    ),
                  )
                else
                  InkWell(
                    onTap: _openFrontCamera,
                    borderRadius: BorderRadius.circular(20),
                    child: DottedBorder(
                      color: dashedStroke,
                      strokeWidth: 1.1,
                      dashPattern: const [6, 4],
                      borderType: BorderType.RRect,
                      radius: const Radius.circular(20),
                      padding: EdgeInsets.zero,
                      child: Container(
                        height: 182,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: dashedFill,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              top: 14,
                              left: 14,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0x8C000000),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'front_camera_badge'.tr,
                                      style: const TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: outerCardBg,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.camera_alt_outlined,
                                      size: 22,
                                      color: subColor,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    child: Text(
                                      'inside_store_photo_tap_hint'.tr,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 13.5,
                                        color: subColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: _openFrontCamera,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      hasPhoto
                          ? 'retake_inside_photo_btn'.tr
                          : 'capture_photo_btn'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Step 2 — Figma `10324:36523` (بيانات المحل).
  Widget _buildStep2StoreData(
      StoreVisitsController controller, bool isDark, Color headlineColor) {
    final subColor = isDark ? Colors.white70 : _bodyGray;
    final cardBg = isDark ? Theme.of(context).cardColor : Colors.white;
    final inputBg = isDark ? Colors.white10 : _cardGray;
    final cardBorder = isDark ? Colors.white12 : const Color(0xFFE5E7EB);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Text(
            'store_data_step_title'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: headlineColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'verify_required_data_subtitle'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 13,
              color: subColor,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cardBorder, width: 0.8),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'openings_count_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: controller.openingsController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => controller.registerActivity(),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'openings_count_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: subColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cardBorder, width: 0.9),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'branches_multi_title'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: headlineColor,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => controller.addVisitBranch(),
                            borderRadius: BorderRadius.circular(99),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: _green, width: 1),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.add_circle_outline_rounded,
                                      color: _green, size: 16),
                                  const SizedBox(width: 5),
                                  Text(
                                    'add_branch_btn'.tr,
                                    style: const TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _green,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      for (int i = 0; i < controller.visitBranches.length; i++)
                        _buildBranchItem(
                            controller, i, isDark, headlineColor, subColor, inputBg),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'cr_number_optional_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: controller.crNumberController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => controller.registerActivity(),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'cr_number_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: subColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBranchItem(
    StoreVisitsController controller,
    int index,
    bool isDark,
    Color headlineColor,
    Color subColor,
    Color inputBg,
  ) {
    final branch = controller.visitBranches[index];
    return KeyedSubtree(
      key: ObjectKey(branch),
      child: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'branch_name_label'.trParams({'num': '${index + 2}'}),
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: headlineColor,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => controller.removeVisitBranch(index),
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: Color(0xFFDC2626)),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: inputBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: TextFormField(
              initialValue: branch.branchName,
              onChanged: (v) {
                branch.branchName = v;
                controller.registerActivity();
              },
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 14,
                color: headlineColor,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'branch_name_hint'.tr,
                hintStyle: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 13,
                  color: subColor,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () {
              branch.underSameStoreSupervision =
                  !branch.underSameStoreSupervision;
              controller.update();
            },
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'branch_same_supervision_label'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      color: headlineColor,
                    ),
                  ),
                ),
                Icon(
                  branch.underSameStoreSupervision
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: branch.underSameStoreSupervision
                      ? headlineColor
                      : subColor,
                  size: 20,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: branch.isCheckingZone
                  ? null
                  : () => _pinBranchLocation(controller, index),
              icon: branch.isCheckingZone
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.location_on_outlined, size: 18),
              label: Text(
                branch.detectedZoneName != null
                    ? branch.detectedZoneName!
                    : 'pin_branch_location_btn'.tr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  /// Step 3 — Figma `10324:36767` (بيانات المسؤول + جهات اتصال المتجر والتدريب).
  Widget _buildStep3ManagerData(
      StoreVisitsController controller, bool isDark, Color headlineColor) {
    final subColor = isDark ? Colors.white70 : _bodyGray;
    final cardBg = isDark ? Theme.of(context).cardColor : Colors.white;
    final inputBg = isDark ? Colors.white10 : _cardGray;
    final cardBorder = isDark ? Colors.white12 : const Color(0xFFE5E7EB);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          Text(
            'manager_data_step_title'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: headlineColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'verify_required_data_subtitle'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 13,
              color: subColor,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cardBorder, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'manager_name_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: controller.managerNameController,
                    enabled: !controller.contactRefused,
                    onChanged: (_) => controller.registerActivity(),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'manager_name_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: subColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'manager_phone_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: controller.phoneController,
                    enabled: !controller.contactRefused,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => controller.registerActivity(),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'manager_phone_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: subColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () =>
                      controller.setContactRefused(!controller.contactRefused),
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Icon(
                        controller.contactRefused
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        color: controller.contactRefused ? _green : subColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'merchant_refused_contact_data'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: headlineColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (controller.contactRefused) ...[
                  const SizedBox(height: 12),
                  Text(
                    'contact_refused_reason_label'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TextField(
                      controller: controller.contactRefusedNotesController,
                      maxLines: 2,
                      onChanged: (_) => controller.registerActivity(),
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        color: headlineColor,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: 'contact_refused_reason_hint'.tr,
                        hintStyle: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 13,
                          color: subColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cardBorder, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'store_contacts_training_title'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () {
                    final sId = widget.visit.storeId ?? 0;
                    if (sId <= 0) {
                      Get.snackbar('', 'store_id_missing_for_contact'.tr,
                          snackPosition: SnackPosition.BOTTOM);
                      return;
                    }
                    AddStoreContactSheet.show(
                      context,
                      storeId: sId,
                      marketerVisitId: int.tryParse(widget.visit.id),
                    );
                  },
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_add_alt_1_outlined,
                            size: 18, color: headlineColor),
                        const SizedBox(width: 8),
                        Text(
                          'add_person_btn'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: headlineColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (controller.storeContacts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...controller.storeContacts.map(
                    (c) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: inputBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.person_outline_rounded,
                              color: _green, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.name,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: headlineColor,
                                  ),
                                ),
                                Text(
                                  c.phone,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 12,
                                    color: subColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Sticky bottom footer matching every frame in Figma `10358:47526`.
  Widget _buildStickyFooter(
      StoreVisitsController controller, bool isDark, Color headlineColor) {
    final secondaryBg = isDark ? Colors.white10 : _btnSecondary;
    final disabledBg = isDark ? Colors.white12 : const Color(0xFFE5E7EB);
    final disabledFg = isDark ? Colors.white38 : const Color(0xFF6B7280);
    final canGoNext = _canProceed(controller);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: _contactManagement,
                    icon: Icon(Icons.phone_outlined,
                        size: 17, color: headlineColor),
                    label: Text(
                      'contact_management_btn'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: headlineColor,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryBg,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () => _showConfidentialReportSheet(controller),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryBg,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'confidential_report_btn'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: headlineColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: canGoNext ? () => _handleNext(controller) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                disabledBackgroundColor: disabledBg,
                disabledForegroundColor: disabledFg,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'next_step_btn'.tr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Live Front Camera Screen (`10328:48538`).
  Widget _buildFrontCameraScreen() {
    final hasLiveCamera =
        _cameraCtrl != null && _cameraCtrl!.value.isInitialized;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101311),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasLiveCamera)
                      FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: _cameraCtrl!.value.previewSize?.height ?? 720,
                          height: _cameraCtrl!.value.previewSize?.width ?? 1280,
                          child: CameraPreview(_cameraCtrl!),
                        ),
                      )
                    else
                      Container(
                        color: const Color(0xFF171A18),
                        alignment: Alignment.center,
                        child: _cameraInitializing
                            ? const CircularProgressIndicator(
                                color: Colors.white)
                            : Text(
                                'front_camera_unavailable_error'.tr,
                                style: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  color: Colors.white70,
                                ),
                              ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _InsideCornerPainter()),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x94000000), Colors.transparent],
                          ),
                        ),
                        child: Column(
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: InkWell(
                                onTap: _handleBack,
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: const BoxDecoration(
                                    color: Color(0x73000000),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.close_rounded,
                                      color: Colors.white, size: 20),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'front_camera_frame_title'.tr,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'camera_frame_subtitle'.tr,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12,
                                color: Color(0xBFFFFFFF),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 168,
                width: double.infinity,
                color: const Color(0xFF101311),
                alignment: Alignment.center,
                child: InkWell(
                  onTap: (_cameraInitializing ||
                          _takingPicture ||
                          (_cameraUnavailable && !kDebugMode))
                      ? null
                      : _takeLiveInsidePhoto,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.4),
                    ),
                    alignment: Alignment.center,
                    child: _takingPicture
                        ? const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.4, color: Colors.white),
                          )
                        : Container(
                            width: 61,
                            height: 61,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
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
  }

  /// Photo Review Screen (`10328:48564`).
  Widget _buildPhotoReviewScreen() {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF111111),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_pendingPhoto != null)
                      Image.file(_pendingPhoto!, fit: BoxFit.cover)
                    else
                      Container(color: Colors.black87),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _InsideCornerPainter()),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x99000000), Colors.transparent],
                          ),
                        ),
                        child: Row(
                          children: [
                            InkWell(
                              onTap: _handleBack,
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: const BoxDecoration(
                                  color: Color(0x80000000),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close_rounded,
                                    color: Colors.white, size: 20),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'review_photo_title'.tr,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 36),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                color: const Color(0xFF111111),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _confirmInsidePhoto,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'use_photo_btn'.tr,
                            style: const TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _openFrontCamera,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _headlineLight,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'retake_photo_btn'.tr,
                            style: const TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InsideCornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromLTWH(
      size.width * 0.08,
      size.height * 0.24,
      size.width * 0.84,
      size.height * 0.50,
    );
    const len = 34.0;
    const r = 10.0;

    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + len)
        ..lineTo(rect.left, rect.top + r)
        ..quadraticBezierTo(rect.left, rect.top, rect.left + r, rect.top)
        ..lineTo(rect.left + len, rect.top),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - len, rect.top)
        ..lineTo(rect.right - r, rect.top)
        ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + r)
        ..lineTo(rect.right, rect.top + len),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.bottom - len)
        ..lineTo(rect.left, rect.bottom - r)
        ..quadraticBezierTo(rect.left, rect.bottom, rect.left + r, rect.bottom)
        ..lineTo(rect.left + len, rect.bottom),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - len, rect.bottom)
        ..lineTo(rect.right - r, rect.bottom)
        ..quadraticBezierTo(
            rect.right, rect.bottom, rect.right, rect.bottom - r)
        ..lineTo(rect.right, rect.bottom - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
