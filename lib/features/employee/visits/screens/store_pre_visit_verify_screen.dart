import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';
import '../controllers/store_visits_controller.dart';
import 'package:sixam_mart/util/app_constants.dart';

/// Result returned when the specialist passes pre-visit verification (Figma A3: 10302..10308).
class StorePreVisitVerifyResult {
  final bool approved;
  final String storeName;
  final File? storefrontPhoto;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final String ownershipStatus; // new | under_review | linked_other
  final int? reviewId;

  const StorePreVisitVerifyResult({
    required this.approved,
    required this.storeName,
    this.storefrontPhoto,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.ownershipStatus = 'new',
    this.reviewId,
  });
}

enum _VerifyStep { intro, camera, reviewPhoto, reviewData, result }

/// Complete 4-step Storefront Capture & Pre-Visit Verification flow matching Figma A3:
/// - Step 1 (`10302:54286`): تحقق من المتجر (intro + dashed rear-camera card + 3 steps)
/// - Step 2a (`10304:54777`): Live rear-camera preview with 4 white corner brackets + single-tap shutter
/// - Step 2b (`10305:55363`): راجع الصورة (full-screen dark frame review)
/// - Step 3 (`10305:55634` / `10307:56461` / `10308:56583`): راجع بيانات المتجر + التحقق من الموقع (50m map)
/// - Step 4 (`10308:57628` / `10308:57815` / `10308:57957`): نتيجة التحقق (new / linked_other / under_review)
class StorePreVisitVerifyScreen extends StatefulWidget {
  final int? storeId;
  final String initialStoreName;
  final double? storeLatitude;
  final double? storeLongitude;

  const StorePreVisitVerifyScreen({
    super.key,
    this.storeId,
    this.initialStoreName = '',
    this.storeLatitude,
    this.storeLongitude,
  });

  @override
  State<StorePreVisitVerifyScreen> createState() =>
      _StorePreVisitVerifyScreenState();
}

class _StorePreVisitVerifyScreenState extends State<StorePreVisitVerifyScreen> {
  static const Color _green = Color(0xFF30913F);
  static const Color _greenDark = Color(0xFF257633);
  static const Color _greenSoftBg = Color(0xFFEFF8F0);
  static const Color _greenBadgeBg = Color(0xFFEBFEEC);
  static const Color _red = Color(0xFFDC2626);
  static const Color _redSoftBg = Color(0xFFFFF1F1);
  static const Color _redBadgeBg = Color(0xFFFDDBDB);
  static const Color _amber = Color(0xFFA96B09);
  static const Color _amberSoftBg = Color(0xFFFFF8E8);
  static const Color _headlineLight = Color(0xFF111B18);
  static const Color _bodyGray = Color(0xFF6B7280);
  static const Color _cardGray = Color(0xFFF6F5F8);
  static const Color _btnSecondary = Color(0xFFF6F6F6);

  late final TextEditingController _nameCtrl;
  _VerifyStep _step = _VerifyStep.intro;
  bool _returnToReviewDataOnCancel = false;

  // Live CameraController for Figma 10304:54777
  CameraController? _cameraCtrl;
  bool _cameraInitializing = false;
  bool _cameraUnavailable = false;
  bool _takingPicture = false;

  File? _photoFile;
  GoogleMapController? _mapCtrl;
  Position? _position;
  double? _distanceMeters;
  bool _locating = false;
  bool _locationError = false;
  bool _gpsServiceDisabled = false;
  bool _permissionDeniedForever = false;
  bool _verifying = false;
  bool _requestingCorrection = false;
  bool _correctionSent = false;

  String? _locationVerdict; // inside | outside | inaccurate
  String? _ownershipStatus; // new | linked_other | under_review
  String? _serverMessage;
  int? _reviewId;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialStoreName);
  }

  @override
  void dispose() {
    _disposeCamera();
    _mapCtrl?.dispose();
    _nameCtrl.dispose();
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

  bool get _hasStoreCoords =>
      widget.storeLatitude != null &&
      widget.storeLongitude != null &&
      widget.storeLatitude != 0 &&
      widget.storeLongitude != 0;

  bool get _isGpsAccurate =>
      _position != null &&
      _position!.accuracy <= 30.0 &&
      !_locationError &&
      !_gpsServiceDisabled &&
      !_permissionDeniedForever;

  bool get _isInsideRange {
    if (_locationVerdict == 'outside') return false;
    if (_distanceMeters != null && _distanceMeters! > 50.0) return false;
    return _isGpsAccurate;
  }

  bool get _canTapVerifyStore =>
      !_locating &&
      !_verifying &&
      _isInsideRange &&
      _nameCtrl.text.trim().isNotEmpty;

  Future<void> _openCameraFrame({bool fromReviewData = false}) async {
    _returnToReviewDataOnCancel = fromReviewData;
    setState(() {
      _step = _VerifyStep.camera;
      _cameraInitializing = true;
      _cameraUnavailable = false;
    });
    await _initRearCamera();
  }

  Future<void> _initRearCamera() async {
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
      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(
        rear,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await ctrl.initialize();
      if (!mounted || _step != _VerifyStep.camera) {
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

  Future<void> _takeLivePhoto() async {
    if (_takingPicture) return;
    setState(() => _takingPicture = true);
    try {
      if (_cameraCtrl != null && _cameraCtrl!.value.isInitialized) {
        final xfile = await _cameraCtrl!.takePicture();
        await _disposeCamera();
        if (!mounted) return;
        setState(() {
          _photoFile = File(xfile.path);
          _correctionSent = false;
          _serverMessage = null;
          _takingPicture = false;
          _step = _VerifyStep.reviewPhoto;
        });
        return;
      }

      // Debug-only fallback for headless Android emulators lacking hardware camera HAL
      if (kDebugMode) {
        final devFile = File('/sdcard/Pictures/storefront_test.png');
        if (devFile.existsSync()) {
          if (!mounted) return;
          setState(() {
            _photoFile = devFile;
            _correctionSent = false;
            _serverMessage = null;
            _takingPicture = false;
            _step = _VerifyStep.reviewPhoto;
          });
          return;
        }
      }

      if (!mounted) return;
      setState(() => _takingPicture = false);
      Get.snackbar('', 'camera_unavailable_error'.tr,
          snackPosition: SnackPosition.BOTTOM);
    } catch (_) {
      if (!mounted) return;
      setState(() => _takingPicture = false);
      Get.snackbar('', 'camera_unavailable_error'.tr,
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _confirmPhotoAndProceed() {
    setState(() {
      _step = _VerifyStep.reviewData;
      _returnToReviewDataOnCancel = false;
      _locationVerdict = null;
      _ownershipStatus = null;
      _serverMessage = null;
      _correctionSent = false;
    });
    _fetchGps();
  }

  Future<void> _fetchGps() async {
    setState(() {
      _locating = true;
      _locationError = false;
      _gpsServiceDisabled = false;
      _permissionDeniedForever = false;
      _locationVerdict = null;
      _serverMessage = null;
      _correctionSent = false;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _gpsServiceDisabled = true;
          _locationError = true;
        });
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _permissionDeniedForever = true;
          _locationError = true;
        });
        return;
      }
      if (perm == LocationPermission.denied) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _locationError = true;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      double? dist;
      if (_hasStoreCoords) {
        dist = Geolocator.distanceBetween(
          pos.latitude,
          pos.longitude,
          widget.storeLatitude!,
          widget.storeLongitude!,
        );
      }
      if (!mounted) return;
      setState(() {
        _position = pos;
        _distanceMeters = dist;
        _locating = false;
        _locationError = pos.accuracy > 30.0;
      });
      _mapCtrl?.animateCamera(
        CameraUpdate.newLatLng(LatLng(pos.latitude, pos.longitude)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _locationError = true;
      });
    }
  }

  Future<void> _verifyStore() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      Get.snackbar('', 'enter_store_name_first'.tr,
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    if (_position == null) {
      await _fetchGps();
      if (_position == null) return;
    }

    setState(() {
      _verifying = true;
      _serverMessage = null;
    });

    try {
      final api = Get.find<ApiClient>();
      final body = <String, dynamic>{
        'store_name': name,
        'latitude': _position!.latitude,
        'longitude': _position!.longitude,
        'accuracy': _position!.accuracy,
        if (widget.storeId != null) 'store_id': widget.storeId,
      };
      final res =
          await api.postData('/api/v1/customer/marketer/stores/verify', body);
      if (!mounted) return;
      if (res.statusCode == 200 && res.body is Map) {
        final data = res.body['data'] as Map? ?? {};
        final loc = data['location'] as Map? ?? {};
        final own = data['ownership'] as Map?;
        final verdict = loc['verdict']?.toString() ?? 'inside';
        final serverDist = (loc['distance_m'] is num)
            ? (loc['distance_m'] as num).toDouble()
            : _distanceMeters;

        if (verdict != 'inside') {
          setState(() {
            _locationVerdict = verdict;
            _distanceMeters = serverDist;
            _locationError = verdict == 'inaccurate';
            _serverMessage = loc['message']?.toString();
            _verifying = false;
          });
          return;
        }

        final status = own?['status']?.toString() ?? 'new';
        setState(() {
          _locationVerdict = verdict;
          _distanceMeters = serverDist;
          _ownershipStatus = status;
          _reviewId = own?['review_id'] is int
              ? own!['review_id'] as int
              : int.tryParse('${own?['review_id'] ?? ''}');
          _serverMessage = own?['message']?.toString();
          _verifying = false;
          _step = _VerifyStep.result;
        });
      } else {
        setState(() {
          _verifying = false;
          _serverMessage = res.body is Map
              ? res.body['message']?.toString()
              : 'verify_store_failed'.tr;
        });
        Get.snackbar('', _serverMessage ?? 'verify_store_failed'.tr,
            snackPosition: SnackPosition.BOTTOM);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _verifying = false);
      Get.snackbar('', 'verify_store_failed'.tr,
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _requestLocationCorrection() async {
    if (_photoFile == null) {
      Get.snackbar('', 'capture_storefront_for_correction'.tr,
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    if (_position == null) return;
    setState(() => _requestingCorrection = true);
    try {
      final api = Get.find<ApiClient>();
      final uri = Uri.parse(
          '${AppConstants.baseUrl}/api/v1/customer/marketer/stores/verify');
      final req = http.MultipartRequest('POST', uri);
      final token = api.token;
      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      req.headers['Accept'] = 'application/json';
      req.fields['store_name'] = _nameCtrl.text.trim();
      req.fields['latitude'] = _position!.latitude.toString();
      req.fields['longitude'] = _position!.longitude.toString();
      req.fields['accuracy'] = _position!.accuracy.toString();
      req.fields['request_location_correction'] = '1';
      if (widget.storeId != null) {
        req.fields['store_id'] = widget.storeId.toString();
      }
      req.files.add(
          await http.MultipartFile.fromPath('front_image', _photoFile!.path));

      final streamed = await req.send();
      final respBody = await streamed.stream.bytesToString();
      if (!mounted) return;
      if (streamed.statusCode == 200 || streamed.statusCode == 201) {
        setState(() {
          _correctionSent = true;
          _requestingCorrection = false;
        });
        Get.snackbar('', 'location_correction_sent'.tr,
            snackPosition: SnackPosition.BOTTOM);
      } else {
        String msg = 'verify_store_failed'.tr;
        try {
          final parsed = jsonDecode(respBody);
          if (parsed is Map && parsed['message'] != null) {
            msg = parsed['message'].toString();
          }
        } catch (_) {}
        setState(() => _requestingCorrection = false);
        Get.snackbar('', msg, snackPosition: SnackPosition.BOTTOM);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _requestingCorrection = false);
      Get.snackbar('', 'verify_store_failed'.tr,
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _handleBack() {
    if (_step == _VerifyStep.result) {
      setState(() => _step = _VerifyStep.reviewData);
    } else if (_step == _VerifyStep.reviewData) {
      setState(() => _step = _VerifyStep.reviewPhoto);
    } else if (_step == _VerifyStep.reviewPhoto) {
      if (_returnToReviewDataOnCancel) {
        _returnToReviewDataOnCancel = false;
        setState(() => _step = _VerifyStep.reviewData);
      } else {
        _openCameraFrame(fromReviewData: false);
      }
    } else if (_step == _VerifyStep.camera) {
      _disposeCamera();
      if (_returnToReviewDataOnCancel) {
        _returnToReviewDataOnCancel = false;
        setState(() => _step = _VerifyStep.reviewData);
      } else {
        setState(() => _step = _VerifyStep.intro);
      }
    } else {
      Get.back();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_step == _VerifyStep.camera) {
      return _buildCameraScreen();
    }
    if (_step == _VerifyStep.reviewPhoto) {
      return _buildPhotoReviewScreen();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? Theme.of(context).scaffoldBackgroundColor : Colors.white;
    final headlineColor = isDark ? Colors.white : _headlineLight;

    final String titleKey;
    final int activeSteps;
    switch (_step) {
      case _VerifyStep.intro:
        titleKey = 'verify_store_header_title';
        activeSteps = 1;
        break;
      case _VerifyStep.reviewData:
        titleKey = 'review_store_data_title';
        activeSteps = 3;
        break;
      case _VerifyStep.result:
        titleKey = 'verification_result_title';
        activeSteps = 4;
        break;
      case _VerifyStep.camera:
      case _VerifyStep.reviewPhoto:
        titleKey = 'review_photo_title';
        activeSteps = 2;
        break;
    }

    return PopScope(
      canPop: _step == _VerifyStep.intro,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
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
            titleKey.tr,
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
              _buildStepDots(activeSteps, isDark),
              Expanded(
                child: _step == _VerifyStep.intro
                    ? _buildIntroBody(isDark, headlineColor)
                    : _step == _VerifyStep.reviewData
                        ? _buildReviewDataBody(isDark, headlineColor)
                        : _buildResultBody(isDark, headlineColor),
              ),
              _buildBottomCta(isDark),
            ],
          ),
        ),
      ),
    );
  }

  /// Exact 5-segment StepDots from Figma (`w: 22, h: 4, gap: 7, radius: 999`).
  Widget _buildStepDots(int activeCount, bool isDark) {
    final inactiveColor = isDark ? Colors.white12 : const Color(0xFFE5E7EB);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(5, (index) {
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

  /// Step 1 — Figma `10302:54286` (تحقق من المتجر).
  Widget _buildIntroBody(bool isDark, Color headlineColor) {
    final subColor = isDark ? Colors.white70 : _bodyGray;
    final outerCardBg = isDark ? Theme.of(context).cardColor : _cardGray;
    final dashedFill = isDark ? const Color(0xFF1E2220) : Colors.white;
    final dashedStroke = isDark ? Colors.white24 : const Color(0xFFD9D9D9);
    final badgeCircleBg = isDark ? Colors.white10 : _btnSecondary;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        children: [
          Text(
            'verify_store_intro_headline'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: headlineColor,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'verify_store_intro_subtitle'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 15,
              color: subColor,
              height: 1.65,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: outerCardBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  'storefront_photo_title'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'storefront_photo_direct_desc'.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    color: subColor,
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => _openCameraFrame(fromReviewData: false),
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
                                    'rear_camera_badge'.tr,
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
                                    'storefront_photo_tap_hint'.tr,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 14,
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
              ],
            ),
          ),
          const SizedBox(height: 24),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'verify_steps_section_title'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: headlineColor,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildNumberedStep(
              '1', 'verify_step_1'.tr, badgeCircleBg, headlineColor),
          const SizedBox(height: 12),
          _buildNumberedStep(
              '2', 'verify_step_2'.tr, badgeCircleBg, headlineColor),
          const SizedBox(height: 12),
          _buildNumberedStep(
              '3', 'verify_step_3'.tr, badgeCircleBg, headlineColor),
        ],
      ),
    );
  }

  Widget _buildNumberedStep(
      String number, String label, Color circleBg, Color textColor) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: circleBg,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: const TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _green,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }

  /// Step 2a — Figma `10304:54777` (Live rear CameraPreview with 4 white corner brackets + single-tap shutter).
  Widget _buildCameraScreen() {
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
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircularProgressIndicator(
                                      color: Colors.white),
                                  const SizedBox(height: 12),
                                  Text(
                                    'camera_loading_hint'.tr,
                                    style: const TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 13,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.videocam_off_outlined,
                                      size: 48, color: Colors.white54),
                                  const SizedBox(height: 10),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 24),
                                    child: Text(
                                      'camera_unavailable_error'.tr,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 13,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _CornerFramePainter()),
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
                              'camera_frame_title'.tr,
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
                      : _takeLivePhoto,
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

  /// Step 2b — Figma `10305:55363` (راجع الصورة — full-screen dark review frame).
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
                    if (_photoFile != null)
                      Image.file(_photoFile!, fit: BoxFit.cover)
                    else
                      Container(color: Colors.black87),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _CornerFramePainter()),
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
                          onPressed: _confirmPhotoAndProceed,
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
                          onPressed: () => _openCameraFrame(
                              fromReviewData: _returnToReviewDataOnCancel),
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

  /// Step 3 — Figma `10305:55634`, `10307:56461`, `10308:56583` (راجع بيانات المتجر).
  Widget _buildReviewDataBody(bool isDark, Color headlineColor) {
    final subColor = isDark ? Colors.white70 : _bodyGray;
    final inputBg = isDark ? Theme.of(context).cardColor : _cardGray;
    final cardBg = isDark ? Theme.of(context).cardColor : Colors.white;
    final cardBorder = isDark ? Colors.white12 : const Color(0xFFE5E7EB);

    final mapTarget = _position != null
        ? LatLng(_position!.latitude, _position!.longitude)
        : (_hasStoreCoords
            ? LatLng(widget.storeLatitude!, widget.storeLongitude!)
            : const LatLng(24.7136, 46.6753));

    final circleCenter = _hasStoreCoords
        ? LatLng(widget.storeLatitude!, widget.storeLongitude!)
        : mapTarget;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 172,
              width: double.infinity,
              color: inputBg,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_photoFile != null)
                    Image.file(_photoFile!, fit: BoxFit.cover)
                  else
                    Center(
                      child: Icon(Icons.storefront_outlined,
                          size: 46, color: subColor),
                    ),
                  Positioned(
                    bottom: 12,
                    left: 12,
                    child: InkWell(
                      onTap: () => _openCameraFrame(fromReviewData: true),
                      borderRadius: BorderRadius.circular(9),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xE61F2421)
                              : const Color(0xF0FFFFFF),
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.camera_alt_outlined,
                                size: 16, color: headlineColor),
                            const SizedBox(width: 6),
                            Text(
                              'retake_photo_btn'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: headlineColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'store_name_label'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: headlineColor,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: inputBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameCtrl,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'enter_store_name_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        color: subColor,
                      ),
                    ),
                  ),
                ),
                Icon(Icons.edit_outlined, size: 18, color: subColor),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'store_name_ocr_hint'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 11,
              color: subColor,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cardBorder, width: 0.8),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on_outlined,
                          color: _green, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'location_verify_title'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: headlineColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'location_verify_50m_desc'.tr,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13,
                                color: subColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 185,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      GoogleMap(
                        onMapCreated: (c) => _mapCtrl = c,
                        initialCameraPosition:
                            CameraPosition(target: mapTarget, zoom: 17),
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        circles: {
                          Circle(
                            circleId: const CircleId('radius_50m'),
                            center: circleCenter,
                            radius: 50,
                            fillColor: _green.withValues(alpha: 0.15),
                            strokeColor: _green.withValues(alpha: 0.6),
                            strokeWidth: 1,
                          ),
                        },
                        markers: {
                          if (_position != null)
                            Marker(
                              markerId: const MarkerId('specialist_loc'),
                              position: LatLng(
                                  _position!.latitude, _position!.longitude),
                            ),
                        },
                      ),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3B82F6),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: Colors.white, width: 1.5),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'your_location_pin_label'.tr,
                                style: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1F2937),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child:
                      _buildLocationStatusBox(isDark, headlineColor, subColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationStatusBox(
      bool isDark, Color headlineColor, Color subColor) {
    final retryBtnBg = isDark ? Colors.white10 : _btnSecondary;

    // Case 1: Waiting for GPS (`10305:55634`)
    if (_locating) {
      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: retryBtnBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.sync_rounded, color: subColor, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'waiting_location_verify_title'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: headlineColor,
                        ),
                      ),
                      Text(
                        'waiting_location_verify_subtitle'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 11,
                          color: subColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _buildRetryButton(retryBtnBg, headlineColor),
        ],
      );
    }

    // Case 2: Outside 50m (`outside` or distance > 50m)
    final isOutside = _locationVerdict == 'outside' ||
        (_distanceMeters != null && _distanceMeters! > 50.0);
    if (isOutside) {
      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? _red.withValues(alpha: 0.16) : _redSoftBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: _red, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'location_outside_title'.tr,
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _red,
                        ),
                      ),
                      Text(
                        _serverMessage ?? 'location_outside_subtitle'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 11,
                          color: isDark ? Colors.red.shade200 : _red,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton.icon(
              onPressed: (_requestingCorrection || _correctionSent)
                  ? null
                  : _requestLocationCorrection,
              icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
              label: Text(
                _correctionSent
                    ? 'location_correction_sent'.tr
                    : 'request_store_location_correction_btn'.tr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _red,
                side: const BorderSide(color: _red),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _buildRetryButton(retryBtnBg, headlineColor),
        ],
      );
    }

    // Case 3: GPS Disabled / Permission Denied Forever / Inaccurate (`10308:56583`)
    if (_gpsServiceDisabled ||
        _permissionDeniedForever ||
        _locationError ||
        _position == null) {
      final errTitle = _gpsServiceDisabled
          ? 'gps_service_disabled_title'.tr
          : 'location_inaccurate_title'.tr;
      final errSubtitle = _gpsServiceDisabled
          ? 'gps_service_disabled_subtitle'.tr
          : (_permissionDeniedForever
              ? 'permission_denied_forever_subtitle'.tr
              : (_serverMessage ?? 'location_inaccurate_subtitle'.tr));

      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? _red.withValues(alpha: 0.16) : _redSoftBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.report_gmailerrorred_rounded,
                    color: _red, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        errTitle,
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _red,
                        ),
                      ),
                      Text(
                        errSubtitle,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 11,
                          color: isDark ? Colors.red.shade200 : _red,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_gpsServiceDisabled || _permissionDeniedForever) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: () {
                  if (_gpsServiceDisabled) {
                    Geolocator.openLocationSettings();
                  } else {
                    Geolocator.openAppSettings();
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _red,
                  side: const BorderSide(color: _red),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  _gpsServiceDisabled
                      ? 'open_location_settings_btn'.tr
                      : 'open_app_settings_btn'.tr,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          _buildRetryButton(retryBtnBg, headlineColor),
        ],
      );
    }

    // Case 4: Inside allowed 50m range (`10307:56461`)
    final quality = _position!.accuracy <= 15
        ? 'gps_quality_excellent'.tr
        : 'gps_quality_good'.tr;
    final detailLine = _distanceMeters != null
        ? 'location_distance_and_accuracy'.trParams({
            'meters': '${_distanceMeters!.round()}',
            'quality': quality,
          })
        : 'location_accuracy_only'.trParams({
            'meters': '${_position!.accuracy.round()}',
            'quality': quality,
          });

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? _green.withValues(alpha: 0.16) : _greenSoftBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_rounded, color: _greenDark, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'location_inside_allowed_title'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.green.shade300 : _greenDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detailLine,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 11,
                    color: isDark ? Colors.green.shade200 : _greenDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRetryButton(Color bg, Color textColor) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: ElevatedButton(
        onPressed: _locating ? null : _fetchGps,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: textColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          'retry_btn'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
      ),
    );
  }

  /// Step 4 — Figma `10308:57628` (new), `10308:57815` (linked_other), `10308:57957` (under_review).
  Widget _buildResultBody(bool isDark, Color headlineColor) {
    final status = _ownershipStatus ?? 'new';
    final isLinked = status == 'linked_other';
    final isUnderReview = status == 'under_review';

    final Color cardBg;
    final Color badgeBg;
    final Color accentText;
    final Color heroStart;
    final Color heroEnd;
    final IconData heroIcon;
    final String badgeText;
    final String descText;

    if (isLinked) {
      cardBg = isDark ? _red.withValues(alpha: 0.14) : _redSoftBg;
      badgeBg = isDark ? _red.withValues(alpha: 0.25) : _redBadgeBg;
      accentText = isDark ? Colors.red.shade300 : _red;
      heroStart = const Color(0xFFEF4444);
      heroEnd = const Color(0xFFB91C1C);
      heroIcon = Icons.close_rounded;
      badgeText = 'verification_badge_linked_other'.tr;
      descText = _serverMessage?.isNotEmpty == true
          ? _serverMessage!
          : 'verification_desc_linked_other'.tr;
    } else if (isUnderReview) {
      cardBg = isDark ? _amber.withValues(alpha: 0.14) : _amberSoftBg;
      badgeBg =
          isDark ? _amber.withValues(alpha: 0.25) : const Color(0xFFFFFDF8);
      accentText = isDark ? Colors.amber.shade300 : _amber;
      heroStart = const Color(0xFFF5B742);
      heroEnd = const Color(0xFFD98A1A);
      heroIcon = Icons.schedule_rounded;
      badgeText = 'verification_badge_under_review'.tr;
      descText = _serverMessage?.isNotEmpty == true
          ? _serverMessage!
          : 'verification_desc_under_review'.tr;
    } else {
      cardBg = isDark ? _green.withValues(alpha: 0.14) : _greenSoftBg;
      badgeBg = isDark ? _green.withValues(alpha: 0.25) : _greenBadgeBg;
      accentText = isDark ? Colors.green.shade300 : _greenDark;
      heroStart = const Color(0xFF6BC947);
      heroEnd = const Color(0xFF2E8E3E);
      heroIcon = Icons.check_rounded;
      badgeText = 'verification_badge_new'.tr;
      descText = 'verification_desc_new'.tr;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                _VerificationHeroBadge(
                  gradientStart: heroStart,
                  gradientEnd: heroEnd,
                  icon: heroIcon,
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accentText,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _nameCtrl.text.trim(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  descText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 15,
                    height: 1.65,
                    color: accentText,
                  ),
                ),
              ],
            ),
          ),
          if (isUnderReview) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_user_outlined,
                      color: accentText, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'temp_visit_under_review_title'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: accentText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'temp_visit_under_review_subtitle'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 12,
                            color: accentText.withValues(alpha: 0.85),
                          ),
                        ),
                        if (_reviewId != null) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () async {
                              if (!Get.isRegistered<StoreVisitsController>()) return;
                              final res = await Get.find<StoreVisitsController>()
                                  .fetchOwnershipReviewStatus(_reviewId!);
                              if (!mounted || res == null) return;
                              final reviewStatus = (res['status'] ?? '').toString();
                              if (reviewStatus == 'approved') {
                                setState(() => _ownershipStatus = 'new');
                                showCustomSnackBar('review_status_approved_msg'.tr, isError: false);
                              } else if (reviewStatus == 'rejected') {
                                setState(() => _ownershipStatus = 'linked_other');
                                showCustomSnackBar('review_status_rejected_msg'.tr, isError: true);
                              } else {
                                showCustomSnackBar('review_status_pending_msg'.tr, isError: false);
                              }
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.refresh_rounded, size: 15, color: accentText),
                                const SizedBox(width: 4),
                                Text(
                                  'check_review_status_btn'.tr,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: accentText,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomCta(bool isDark) {
    final disabledBg = isDark ? Colors.white12 : const Color(0xFFE5E7EB);
    final disabledFg = isDark ? Colors.white38 : const Color(0xFF6B7280);

    String label;
    VoidCallback? onTap;
    bool loading = false;

    if (_step == _VerifyStep.intro) {
      label = 'capture_photo_btn'.tr;
      onTap = () => _openCameraFrame(fromReviewData: false);
    } else if (_step == _VerifyStep.reviewData) {
      label = 'verify_store_btn'.tr;
      loading = _verifying;
      onTap = _canTapVerifyStore ? _verifyStore : null;
    } else {
      final status = _ownershipStatus ?? 'new';
      if (status == 'linked_other') {
        label = 'explore_today_visits_btn'.tr;
        onTap = () => Get.back(result: null);
      } else if (status == 'under_review') {
        label = 'start_visit_under_review_btn'.tr;
        onTap = () => Get.back(
              result: StorePreVisitVerifyResult(
                approved: true,
                storeName: _nameCtrl.text.trim(),
                storefrontPhoto: _photoFile,
                latitude: _position?.latitude,
                longitude: _position?.longitude,
                accuracy: _position?.accuracy,
                ownershipStatus: 'under_review',
                reviewId: _reviewId,
              ),
            );
      } else {
        label = 'confirm_and_start_visit_btn'.tr;
        onTap = () => Get.back(
              result: StorePreVisitVerifyResult(
                approved: true,
                storeName: _nameCtrl.text.trim(),
                storefrontPhoto: _photoFile,
                latitude: _position?.latitude,
                longitude: _position?.longitude,
                accuracy: _position?.accuracy,
                ownershipStatus: 'new',
                reviewId: _reviewId,
              ),
            );
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
          onPressed: loading ? null : onTap,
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
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: Colors.white),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Concentric halo + gradient circle + decorative dots matching Figma `10308:57628/57815/57957`.
class _VerificationHeroBadge extends StatelessWidget {
  final Color gradientStart;
  final Color gradientEnd;
  final IconData icon;

  const _VerificationHeroBadge({
    required this.gradientStart,
    required this.gradientEnd,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 174,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
              left: 20,
              top: 34,
              child: _dot(7, gradientStart.withValues(alpha: 0.3))),
          Positioned(
              left: 4,
              top: 60,
              child: _dot(11, gradientStart.withValues(alpha: 0.25))),
          Positioned(
              left: 24,
              top: 82,
              child: _dot(7, gradientStart.withValues(alpha: 0.35))),
          Positioned(
              left: 36,
              top: 10,
              child: _dot(5, gradientStart.withValues(alpha: 0.25))),
          Positioned(
              right: 8,
              top: 26,
              child: _dot(7, gradientStart.withValues(alpha: 0.3))),
          Positioned(
              right: 20,
              top: 10,
              child: _dot(5, gradientStart.withValues(alpha: 0.25))),
          Positioned(
              right: 12,
              top: 48,
              child: _dot(4, gradientStart.withValues(alpha: 0.35))),
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: gradientStart.withValues(alpha: 0.2),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [gradientStart, gradientEnd],
                ),
              ),
              child: Icon(icon, color: Colors.white, size: 46),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// 4 white corner framing brackets matching Figma `10304:54777` & `10305:55363`.
class _CornerFramePainter extends CustomPainter {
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
