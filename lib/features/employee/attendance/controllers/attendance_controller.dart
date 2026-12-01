import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';
import '../../controllers/employee_shift_controller.dart';
import '../../services/marketer_shift_service.dart';
import '../models/work_zone_model.dart';

enum GeofenceStatus { checking, inside, outside, error }

class AttendanceController extends GetxController implements GetxService {
  List<WorkZoneModel> zones = WorkZoneModel.defaultZones;
  WorkZoneModel? selectedZone;
  bool isZoneLocked = false;
  int? lockedZoneId;
  String? lockedAt;

  bool isLoadingZones = false;
  bool isLockingZone = false;
  bool isStartingShift = false;
  DateTime? attendanceConfirmedTime;

  // Stepper: 0 = الموقع, 1 = الصورة, 2 = تأكيد
  int currentStep = 0;

  // Geofence & Location
  // Never assume 'inside': the screen used to show it before any check ran.
  GeofenceStatus geofenceStatus = GeofenceStatus.checking;
  bool _geofenceCheckInFlight = false;
  bool hasRealLocation = false;
  LatLng? userLocation;
  bool isLoadingLocation = false;
  bool pendingSupervisorApproval = false;
  String selectedChangeReason = 'wrong_zone_selected'.tr;
  String additionalChangeNotes = '';

  // Selfie
  XFile? selfieImage;
  final ImagePicker _picker = ImagePicker();

  MarketerShiftService get _service {
    if (Get.isRegistered<MarketerShiftService>()) {
      return Get.find<MarketerShiftService>();
    }
    return Get.put(MarketerShiftService(apiClient: Get.find()), permanent: true);
  }

  @override
  void onInit() {
    super.onInit();
    fetchUserLocation();
    loadZones();
  }

  /// 1) Load Zones from API: GET /api/v1/customer/marketer/zones
  Future<void> loadZones() async {
    isLoadingZones = true;
    update();
    try {
      final res = await _service.getZones();
      if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
        final data = res.body['data'];
        lockedZoneId = int.tryParse('${data['locked_zone_id']}');
        lockedAt = data['locked_at']?.toString();

        if (data['zones'] is List) {
          final List rawZones = data['zones'];
          if (rawZones.isNotEmpty) {
            zones = rawZones
                .map((z) => WorkZoneModel.fromJson(z as Map<String, dynamic>, lockedZoneId: lockedZoneId))
                .toList();
          }
        }

        if (lockedZoneId != null) {
          isZoneLocked = true;
          final match = zones.firstWhereOrNull((z) => z.id == lockedZoneId);
          if (match != null) {
            selectedZone = match;
          }
        } else if (zones.isNotEmpty && selectedZone == null) {
          selectedZone = zones.firstWhereOrNull((z) => z.isAvailable) ?? zones.first;
        }
      }
    } catch (e) {
      debugPrint('❌ [AttendanceController] loadZones error: $e');
    } finally {
      isLoadingZones = false;
      update();
    }
  }

  /// Lock Zone via API: POST /api/v1/customer/marketer/zone/lock
  Future<bool> lockZoneApi({
    required VoidCallback onSuccess,
    required Function(String error) onError,
  }) async {
    if (selectedZone == null) {
      onError('select_zone_first'.tr);
      return false;
    }

    isLockingZone = true;
    update();

    try {
      if (userLocation == null) {
        await fetchUserLocation();
      }

      final lat = userLocation?.latitude ?? selectedZone!.latitude;
      final lng = userLocation?.longitude ?? selectedZone!.longitude;

      final res = await _service.lockZone(
        zoneId: selectedZone!.id,
        lat: lat,
        lng: lng,
      );

      isLockingZone = false;
      update();

      if (res.statusCode == 200) {
        isZoneLocked = true;
        lockedZoneId = selectedZone!.id;
        update();
        onSuccess();
        return true;
      } else {
        final msg = res.body?['message'] ?? 'failed_to_lock_zone'.tr;
        onError(msg.toString());
        return false;
      }
    } catch (e) {
      isLockingZone = false;
      update();
      onError('${'failed_to_lock_zone'.tr}: $e');
      return false;
    }
  }

  Future<void> fetchUserLocation() async {
    isLoadingLocation = true;
    update();
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 5),
          ),
        );
        userLocation = LatLng(position.latitude, position.longitude);
        hasRealLocation = true;
      } else {
        hasRealLocation = false;
        userLocation ??= LatLng(
          selectedZone?.latitude ?? 24.7136,
          selectedZone?.longitude ?? 46.6753,
        );
      }
    } catch (_) {
      hasRealLocation = false;
      userLocation ??= LatLng(
        selectedZone?.latitude ?? 24.7136,
        selectedZone?.longitude ?? 46.6753,
      );
    } finally {
      isLoadingLocation = false;
      update();
    }
  }

  void selectZone(WorkZoneModel zone) {
    if (!isZoneLocked && zone.isAvailable) {
      selectedZone = zone;
      userLocation ??= LatLng(zone.latitude, zone.longitude);
      update();
    }
  }

  void lockAndConfirmZone() {
    isZoneLocked = true;
    update();
  }

  void setStep(int step) {
    currentStep = step;
    update();
  }

  /// Marks the location step as not yet verified (call before opening it).
  void resetGeofence() {
    geofenceStatus = GeofenceStatus.checking;
    update();
  }

  /// Runs the check once if it hasn't run yet for this screen visit.
  void ensureGeofenceChecked() {
    if (geofenceStatus == GeofenceStatus.checking && !_geofenceCheckInFlight) {
      checkGeofence();
    }
  }

  Future<void> checkGeofence() async {
    if (_geofenceCheckInFlight) return;
    _geofenceCheckInFlight = true;
    geofenceStatus = GeofenceStatus.checking;
    update();
    try {
      if (selectedZone == null || selectedZone!.launchAreas.isEmpty && selectedZone!.polygon.isEmpty) {
        await loadZones();
      }
      await fetchUserLocation();

      final zone = selectedZone;
      if (zone == null || userLocation == null || !hasRealLocation) {
        // No real GPS fix -> presence can't be confirmed. (Previously this fell
        // back to the zone centre and reported "inside".)
        geofenceStatus = GeofenceStatus.outside;
        if (!hasRealLocation) showCustomSnackBar('location_required_for_attendance'.tr, isError: true);
      } else {
        final distance = Geolocator.distanceBetween(
          userLocation!.latitude,
          userLocation!.longitude,
          zone.latitude,
          zone.longitude,
        );
        geofenceStatus = zone.containsPoint(userLocation!.latitude, userLocation!.longitude,
                distanceToCenterMeters: distance)
            ? GeofenceStatus.inside
            : GeofenceStatus.outside;
      }
    } finally {
      _geofenceCheckInFlight = false;
      update();
    }
  }

  void simulateOutsideGeofence() {
    geofenceStatus = GeofenceStatus.outside;
    update();
  }

  Future<void> captureSelfie({bool fromGallery = false}) async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera, // camera only (attendance proof)
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (photo != null) {
        selfieImage = photo;
        update();
      }
    } catch (_) {
      try {
        final XFile? photo = await _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        if (photo != null) {
          selfieImage = photo;
          update();
        }
      } catch (_) {}
    }
  }

  void clearSelfie() {
    selfieImage = null;
    update();
  }

  /// Request Zone Change: POST /api/v1/customer/marketer/zone/change-request
  Future<bool> submitChangeZoneRequest({
    required String reason,
    String? notes,
    VoidCallback? onSuccess,
    Function(String error)? onError,
  }) async {
    selectedChangeReason = reason;
    additionalChangeNotes = notes ?? '';
    update();

    if (selectedZone == null) return false;

    try {
      final res = await _service.requestZoneChange(
        requestedZoneId: selectedZone!.id,
        reason: '$reason ${notes ?? ''}'.trim(),
      );

      if (res.statusCode == 200) {
        pendingSupervisorApproval = true;
        update();
        if (onSuccess != null) onSuccess();
        showCustomSnackBar('zone_change_request_submitted'.tr, isError: false);
        return true;
      } else {
        final msg = res.body?['message'] ?? 'failed_to_send_request'.tr;
        if (onError != null) onError(msg.toString());
        showCustomSnackBar(msg.toString(), isError: true);
        return false;
      }
    } catch (e) {
      final msg = '${'failed_to_send_request'.tr}: $e';
      if (onError != null) onError(msg);
      showCustomSnackBar(msg, isError: true);
      return false;
    }
  }

  /// Complete Attendance -> Starts shift via backend API
  Future<bool> completeAttendance() async {
    isStartingShift = true;
    update();

    if (userLocation == null) {
      await fetchUserLocation();
    }

    final lat = userLocation?.latitude ?? selectedZone?.latitude ?? 24.7136;
    final lng = userLocation?.longitude ?? selectedZone?.longitude ?? 46.6753;

    bool success = false;
    if (Get.isRegistered<EmployeeShiftController>()) {
      success = await Get.find<EmployeeShiftController>().startShiftApi(
        lat: lat,
        lng: lng,
        selfie: selfieImage,
      );
    } else {
      success = true;
    }

    isStartingShift = false;
    if (success) {
      attendanceConfirmedTime = DateTime.now();
      setStep(2);
    }
    update();
    return success;
  }
}
