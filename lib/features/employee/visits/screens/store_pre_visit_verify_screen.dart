import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';

/// Pre-Visit Store Verification Screen (A3) — Figma 10305:55634 / 10328:48538
/// - Captures storefront photo (with retake) + editable store name
/// - Displays live 50m radius verification circle & GPS accuracy indicator
/// - Calls POST /api/v1/customer/marketer/stores/verify (Nasser's backend service)
/// - Handles 3 verdicts: new | linked_other (blocked) | under_review
class StorePreVisitVerifyScreen extends StatefulWidget {
  final int? storeId;
  final String initialStoreName;
  final VoidCallback? onVerifiedProceed;

  const StorePreVisitVerifyScreen({
    super.key,
    this.storeId,
    this.initialStoreName = '',
    this.onVerifiedProceed,
  });

  @override
  State<StorePreVisitVerifyScreen> createState() => _StorePreVisitVerifyScreenState();
}

class _StorePreVisitVerifyScreenState extends State<StorePreVisitVerifyScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);
  static const double _allowedRadiusMeters = 50.0;

  final TextEditingController _storeNameController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  XFile? _storefrontPhoto;
  Position? _currentPosition;
  bool _isLocating = false;
  bool _isVerifying = false;
  bool _isSubmittingCorrection = false;
  bool _correctionRequested = false;
  String? _locationVerdict; // inside | outside | inaccurate
  String? _ownershipStatus; // new | linked_other | under_review
  String? _serverMessage;

  @override
  void initState() {
    super.initState();
    _storeNameController.text = widget.initialStoreName;
    _fetchCurrentLocation();
  }

  @override
  void dispose() {
    _storeNameController.dispose();
    super.dispose();
  }

  Future<void> _captureStorefront() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      imageQuality: 80,
    );
    if (file != null && mounted) {
      setState(() => _storefrontPhoto = file);
    }
  }

  Future<void> _fetchCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) {
        setState(() {
          _currentPosition = pos;
          _isLocating = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  Future<void> _verifyStore() async {
    final name = _storeNameController.text.trim();
    if (name.isEmpty) {
      showCustomSnackBar('enter_store_name_first'.tr, isError: true);
      return;
    }
    if (_currentPosition == null) {
      await _fetchCurrentLocation();
      if (_currentPosition == null) {
        showCustomSnackBar('waiting_location_accuracy'.tr, isError: true);
        return;
      }
    }

    setState(() => _isVerifying = true);
    try {
      final res = await Get.find<ApiClient>().postData(
        '/api/v1/customer/marketer/stores/verify',
        {
          'store_name': name,
          'latitude': _currentPosition!.latitude,
          'longitude': _currentPosition!.longitude,
          'accuracy': _currentPosition!.accuracy,
          if (widget.storeId != null) 'store_id': widget.storeId,
        },
      );
      final data = res.body is Map ? (res.body['data'] as Map?) : null;
      if (!mounted) return;
      if (res.statusCode == 200 && data != null) {
        final loc = data['location'] as Map?;
        final own = data['ownership'] as Map?;
        setState(() {
          _locationVerdict = loc?['verdict']?.toString();
          _ownershipStatus = own?['status']?.toString();
          _serverMessage = own?['message']?.toString() ?? loc?['message']?.toString();
        });
      } else {
        final msg = (res.body is Map ? res.body['message']?.toString() : null) ?? 'verify_store_failed'.tr;
        showCustomSnackBar(msg, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _requestLocationCorrection() async {
    if (_currentPosition == null) {
      await _fetchCurrentLocation();
      if (_currentPosition == null) {
        showCustomSnackBar('waiting_location_accuracy'.tr, isError: true);
        return;
      }
    }
    if (_storefrontPhoto == null) {
      showCustomSnackBar('capture_storefront_for_correction'.tr, isError: true);
      return;
    }
    setState(() => _isSubmittingCorrection = true);
    try {
      final res = await Get.find<ApiClient>().postMultipartData(
        '/api/v1/customer/marketer/stores/verify',
        {
          'store_name': _storeNameController.text.trim(),
          'latitude': _currentPosition!.latitude.toString(),
          'longitude': _currentPosition!.longitude.toString(),
          'accuracy': _currentPosition!.accuracy.toString(),
          'request_location_correction': '1',
          if (widget.storeId != null) 'store_id': widget.storeId.toString(),
        },
        [MultipartBody('front_image', _storefrontPhoto!)],
      );
      if (!mounted) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        setState(() => _correctionRequested = true);
        showCustomSnackBar('location_correction_sent'.tr, isError: false);
      } else {
        final msg = (res.body is Map ? res.body['message']?.toString() : null) ?? 'verify_store_failed'.tr;
        showCustomSnackBar(msg, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSubmittingCorrection = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;
        final bg = isDark ? const Color(0xFF121418) : const Color(0xFFF8F9FA);
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final textColor = isDark ? Colors.white : const Color(0xFF111B18);
        final subText = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
        final borderColor = isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);

        final LatLng mapTarget = _currentPosition != null
            ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
            : const LatLng(24.7136, 46.6753);

        final bool isLocationError = _locationVerdict == 'outside' || _locationVerdict == 'inaccurate';
        final bool isBlocked = _ownershipStatus == 'linked_other';
        final bool canProceed = _locationVerdict == 'inside' &&
            (_ownershipStatus == 'new' || _ownershipStatus == 'under_review');

        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: cardBg,
            elevation: 0,
            centerTitle: true,
            title: Text(
              'review_store_data_title'.tr,
              style: TextStyle(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w700, color: textColor),
            ),
            leading: IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: textColor),
              onPressed: () => Get.back(),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Storefront Photo Frame + Retake
                Container(
                  height: 170,
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_storefrontPhoto != null)
                        Image.file(File(_storefrontPhoto!.path), fit: BoxFit.cover)
                      else
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.storefront_outlined, size: 42, color: subText),
                              const SizedBox(height: 8),
                              Text('capture_storefront_hint'.tr, style: TextStyle(fontFamily: 'Tajawal', fontSize: 13, color: subText)),
                            ],
                          ),
                        ),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        child: ElevatedButton.icon(
                          onPressed: _captureStorefront,
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: Text(
                            _storefrontPhoto != null ? 'retake_photo_btn'.tr : 'capture_photo'.tr,
                            style: const TextStyle(fontFamily: 'Tajawal', fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: cardBg.withValues(alpha: 0.92),
                            foregroundColor: textColor,
                            elevation: 1,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Store Name Input
                Text('store_name_label'.tr, style: TextStyle(fontFamily: 'Tajawal', fontSize: 13.5, fontWeight: FontWeight.w700, color: textColor)),
                const SizedBox(height: 6),
                TextField(
                  controller: _storeNameController,
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 14.5, color: textColor),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: cardBg,
                    hintText: 'enter_store_name_hint'.tr,
                    hintStyle: TextStyle(fontFamily: 'Tajawal', fontSize: 13.5, color: subText),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. 50m Radius Location Verification Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.my_location_rounded, size: 18, color: _primaryGreen),
                          const SizedBox(width: 6),
                          Text('location_verify_title'.tr, style: TextStyle(fontFamily: 'Tajawal', fontSize: 14.5, fontWeight: FontWeight.w700, color: textColor)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('location_verify_50m_desc'.tr, style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: subText)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 170,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: GoogleMap(
                            initialCameraPosition: CameraPosition(target: mapTarget, zoom: 17),
                            myLocationEnabled: true,
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                            circles: {
                              Circle(
                                circleId: const CircleId('verify_50m'),
                                center: mapTarget,
                                radius: _allowedRadiusMeters,
                                fillColor: _primaryGreen.withValues(alpha: 0.16),
                                strokeColor: _primaryGreen,
                                strokeWidth: 2,
                              ),
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _currentPosition != null
                                  ? 'gps_accuracy_meters'.trParams({'meters': _currentPosition!.accuracy.toStringAsFixed(0)})
                                  : 'waiting_location_accuracy'.tr,
                              style: TextStyle(fontFamily: 'Tajawal', fontSize: 12.5, fontWeight: FontWeight.w600, color: subText),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _isLocating ? null : _fetchCurrentLocation,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: Text('retry_btn'.tr, style: const TextStyle(fontFamily: 'Tajawal', fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (_serverMessage != null && _serverMessage!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (isBlocked || isLocationError)
                          ? (isDark ? const Color(0xFF3A1618) : const Color(0xFFFEE2E2))
                          : (isDark ? const Color(0xFF163E20) : const Color(0xFFE8F5E9)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _serverMessage!,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: (isBlocked || isLocationError)
                            ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
                            : (isDark ? const Color(0xFF81C784) : _primaryGreen),
                      ),
                    ),
                  ),
                ],

                if (_locationVerdict == 'outside') ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: (_isSubmittingCorrection || _correctionRequested)
                          ? null
                          : _requestLocationCorrection,
                      icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                      label: Text(
                        _correctionRequested
                            ? 'location_correction_sent'.tr
                            : 'request_store_location_correction_btn'.tr,
                        style: const TextStyle(fontFamily: 'Tajawal', fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
                        side: BorderSide(color: isDark ? const Color(0xFFD97706) : const Color(0xFFF59E0B)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: (_isVerifying || isBlocked)
                        ? null
                        : (canProceed
                            ? () {
                                if (widget.onVerifiedProceed != null) {
                                  widget.onVerifiedProceed!();
                                } else {
                                  Get.back(result: {
                                    'verified': true,
                                    'store_name': _storeNameController.text.trim(),
                                    'latitude': _currentPosition?.latitude,
                                    'longitude': _currentPosition?.longitude,
                                    'photo_path': _storefrontPhoto?.path,
                                    'location_verdict': _locationVerdict,
                                    'ownership_status': _ownershipStatus,
                                  });
                                }
                              }
                            : _verifyStore),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isBlocked ? const Color(0xFF9CA3AF) : _primaryGreen,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isVerifying
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(
                            canProceed ? 'confirm_and_start_visit_btn'.tr : 'verify_store_btn'.tr,
                            style: const TextStyle(fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
