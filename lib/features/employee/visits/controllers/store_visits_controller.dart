import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:url_launcher/url_launcher.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:sixam_mart/features/profile/controllers/profile_controller.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/util/app_constants.dart';
import '../models/store_visit_model.dart';
import 'visit_draft_store.dart';
import '../widgets/location_accuracy_wait_dialog.dart';
import '../models/marketer_lead_model.dart';
import '../models/store_contact_model.dart';
import '../models/merchant_promo_model.dart';
import '../models/not_closing_reason.dart';
import '../domain/models/contract_activation_model.dart';
import '../../controllers/employee_shift_controller.dart';
import '../../models/employee_shift_model.dart';
import '../../alerts/controllers/anti_fraud_alerts_controller.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';

class StoreVisitsController extends GetxController {
  final ImagePicker _picker = ImagePicker();

  // Daily target constants
  // Approved daily target (16 successful visits). The server sends the real
  // value; this is only the fallback when it doesn't.
  static const int dailyTargetVisits = 16;
  static const int autoExtensionMinutes = 30;
  /// Visit extension is disabled by management (20-minute cap).
  static const bool visitExtensionEnabled = false;

  // Visit rules come from the server (business_settings, editable by admin);
  // these are only the fallbacks until GET marketer/visit-rules answers.
  int _baseVisitMinutes = 20;
  int _closeRadiusMeters = 50;
  bool _closeRequiresLocation = true;
  // GPS fixes with a worse error margin than the store radius itself can't
  // reliably tell inside from outside -- trusting them either way risks a
  // false "inside the range" (field-ops audit, Ali/Mahmoud 2026-11-30).
  int _maxLocationAccuracyMeters = 30;
  // Wait for this accuracy before judging (Ali, CTG case 2026-12-04), and the
  // fixed upper cap for the GPS-error tolerance beyond the store radius.
  int _targetLocationAccuracyMeters = 20;
  int _locationHardCapMeters = 80;
  String _workAreaTitle = '';
  int? _lastGeofenceRejectedMeters;
  int? get lastGeofenceRejectedMeters => _lastGeofenceRejectedMeters;
  bool _sendingLocationCorrection = false;
  bool get sendingLocationCorrection => _sendingLocationCorrection;
  int get baseMaxVisitMinutes => _baseVisitMinutes;
  int get closeRadiusMeters => _closeRadiusMeters;
  bool get closeRequiresLocation => _closeRequiresLocation;

  Future<void> loadVisitRules() async {
    try {
      if (!Get.isRegistered<ApiClient>()) return;
      final res = await Get.find<ApiClient>().getData(
        AppConstants.marketerVisitRulesUri,
        useEtag: false,
        headers: {'X-No-ETag': '1', 'Cache-Control': 'no-cache'},
      );
      final body = res.body;
      final data = (res.statusCode == 200 && body is Map) ? body['data'] : null;
      if (data is Map) {
        _baseVisitMinutes = int.tryParse('${data['base_visit_minutes']}') ?? _baseVisitMinutes;
        _closeRadiusMeters = int.tryParse('${data['close_radius_m']}') ?? _closeRadiusMeters;
        _closeRequiresLocation = data['close_requires_location'] != false;
        _maxLocationAccuracyMeters = int.tryParse('${data['max_location_accuracy_m']}') ?? _maxLocationAccuracyMeters;
        _targetLocationAccuracyMeters = int.tryParse('${data['target_location_accuracy_m']}') ?? _targetLocationAccuracyMeters;
        _locationHardCapMeters = int.tryParse('${data['location_hard_cap_m']}') ?? _locationHardCapMeters;
        final title = '${data['work_area_title'] ?? ''}'.trim();
        if (title.isNotEmpty) _workAreaTitle = title;
        update();
      }
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] loadVisitRules: $e');
    }
  }

  int _extensionMinutes = 0;
  int get extensionMinutes => _extensionMinutes;

  bool _isAutoExtended = false;
  bool get isAutoExtended => _isAutoExtended;

  int get maxVisitMinutes => baseMaxVisitMinutes + _extensionMinutes;

  // Active filter tab: 0 = الكل, 1 = مجدول, 2 = مكتمل, 3 = متابعة
  int _selectedFilterIndex = 0;
  int get selectedFilterIndex => _selectedFilterIndex;

  // Active visit state
  StoreVisitModel? _activeVisit;
  StoreVisitModel? get activeVisit => _activeVisit;

  Timer? _visitTimer;
  int _elapsedVisitSeconds = 0;
  int get elapsedVisitSeconds => _elapsedVisitSeconds;
  int get remainingVisitSeconds => (maxVisitMinutes * 60) - _elapsedVisitSeconds;
  int get remainingMinutes => ((maxVisitMinutes * 60 - _elapsedVisitSeconds) / 60).clamp(0, maxVisitMinutes).ceil();
  double get progressPercent => (_elapsedVisitSeconds / (maxVisitMinutes * 60)).clamp(0.0, 1.0);

  // Inactivity tracking (10-minute threshold)
  int _inactivitySeconds = 0;
  int get inactivitySeconds => _inactivitySeconds;
  static const int inactivityThresholdSeconds = 600; // 10 minutes

  // Inactivity Alert logs matching Figma
  final List<Map<String, dynamic>> _alertHistory = [];
  List<Map<String, dynamic>> get alertHistory => _alertHistory;

  bool isAlertsLogExpanded = false;
  bool isActiveAlertDismissed = false;

  void toggleAlertsLog() {
    isAlertsLogExpanded = !isAlertsLogExpanded;
    update();
  }

  void dismissActiveAlert() {
    isActiveAlertDismissed = true;
    update();
  }

  void addAlertLog({required String title, required String time, required int level}) {
    _alertHistory.add({
      'title': title,
      'time': time,
      'level': level,
    });
    isActiveAlertDismissed = false;
    update();
  }

  // Form state for active visit
  final TextEditingController storeNameController = TextEditingController();
  final TextEditingController managerNameController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController openingsController = TextEditingController(text: '1');
  final TextEditingController crNumberController = TextEditingController();
  final TextEditingController crRefusedReasonController = TextEditingController();

  /// The merchant refused to share the commercial register (documented with
  /// a mandatory reason instead of leaving the CR silently empty).
  bool _crRefused = false;
  bool get crRefused => _crRefused;
  void setCrRefused(bool value) {
    _crRefused = value;
    if (value) {
      crNumberController.clear();
      clearCrVerification();
    }
    update();
    _scheduleVisitDraftSave();
  }

  void _loadCrRefusal(StoreVisitModel visit) {
    _crRefused = visit.crRefused;
    crRefusedReasonController.text = visit.crRefusedReason ?? '';
  }
  final TextEditingController nextAppointmentController = TextEditingController();
  final TextEditingController commitmentsController = TextEditingController();
  final TextEditingController obstaclesController = TextEditingController();
  final TextEditingController otherReasonController = TextEditingController();
  final TextEditingController confidentialNotesController = TextEditingController();

  // R02: Decision Maker fields ('العامل موجود والمالك غائب')
  final TextEditingController decisionMakerNameController = TextEditingController();
  final TextEditingController decisionMakerPhoneController = TextEditingController();
  String? _selectedDecisionMakerBestTime;
  String? get selectedDecisionMakerBestTime => _selectedDecisionMakerBestTime;
  String? _selectedInterviewedPersonRole;
  String? get selectedInterviewedPersonRole => _selectedInterviewedPersonRole;

  void setDecisionMakerBestTime(String? time) {
    _selectedDecisionMakerBestTime = time;
    registerActivity();
    update();
  }

  void setInterviewedPersonRole(String? role) {
    _selectedInterviewedPersonRole = role;
    registerActivity();
    update();
  }

  // Dynamic conditional controllers
  final TextEditingController reasonNotMetController = TextEditingController();
  final TextEditingController reasonRejectedController = TextEditingController();
  final TextEditingController reasonDisqualifiedController = TextEditingController();
  final TextEditingController confidentialTitleController = TextEditingController();

  StorePipelineStep _selectedPipelineStep = StorePipelineStep.notMet;
  StorePipelineStep get selectedPipelineStep => _selectedPipelineStep;

  String _selectedInterestStatus = 'very_interested';
  String get selectedInterestStatus => _selectedInterestStatus;

  void setInterestStatus(String status) {
    _selectedInterestStatus = status;
    registerActivity();
    update();
  }

  NotClosingReason? _selectedNotClosingReason;
  NotClosingReason? get selectedNotClosingReason => _selectedNotClosingReason;

  void setSelectedNotClosingReason(NotClosingReason reason) {
    _selectedNotClosingReason = reason;
    _selectedClosingReason = reason.key;
    _selectedObstacle = reason.label;
    if (reason == NotClosingReason.other) {
      obstaclesController.text = otherReasonController.text;
    } else {
      obstaclesController.text = reason.label;
    }
    registerActivity();
    update();
  }

  static const List<String> predefinedObstacles = [
    'يحتاج وقت للتفكير',
    'طلب عرض مختلف',
    'بانتظار موافقة المالك',
    'يحتاج تفاصيل إضافية',
    'غير متأكد من الخدمة',
    'مشغول حالياً',
    'المحل مغلق',
    'المحل غير موجود',
    'سبب آخر',
  ];

  String? _selectedObstacle;
  String? get selectedObstacle => _selectedObstacle;

  void setSelectedObstacle(String? obstacle) {
    _selectedObstacle = obstacle;
    if (obstacle != null) {
      final matched = NotClosingReason.fromKey(obstacle);
      _selectedNotClosingReason = matched;
      _selectedClosingReason = matched.key;
      if (matched == NotClosingReason.other || obstacle == 'سبب آخر') {
        obstaclesController.text = otherReasonController.text;
      } else {
        obstaclesController.text = matched.label;
      }
    } else {
      _selectedNotClosingReason = null;
      _selectedClosingReason = null;
      obstaclesController.clear();
    }
    registerActivity();
    update();
  }

  void setOtherReason(String text) {
    otherReasonController.text = text;
    if (_selectedNotClosingReason == NotClosingReason.other || _selectedObstacle == 'سبب آخر') {
      obstaclesController.text = text;
    }
    registerActivity();
    update();
  }

  String? _selectedClosingReason;
  String? get selectedClosingReason => _selectedClosingReason;

  void setClosingReason(String? reason) {
    if (reason == null) {
      _selectedClosingReason = null;
      _selectedNotClosingReason = null;
    } else {
      final matched = NotClosingReason.fromKey(reason);
      _selectedNotClosingReason = matched;
      _selectedClosingReason = matched.key;
    }
    registerActivity();
    update();
  }

  DateTime? _selectedFollowUpDate;
  DateTime? get selectedFollowUpDate => _selectedFollowUpDate;

  TimeOfDay? _selectedFollowUpTime;
  TimeOfDay? get selectedFollowUpTime => _selectedFollowUpTime;

  String? _frontImagePath;
  String? get frontImagePath => _frontImagePath;

  DateTime? _frontPhotoCapturedTime;
  DateTime? get frontPhotoCapturedTime => _frontPhotoCapturedTime;

  String? _insideImagePath;
  String? get insideImagePath => _insideImagePath;

  DateTime? _insidePhotoCapturedTime;
  DateTime? get insidePhotoCapturedTime => _insidePhotoCapturedTime;

  bool _isConfidentialReportExpanded = false;
  bool get isConfidentialReportExpanded => _isConfidentialReportExpanded;

  bool isLoading = false;

  String get zoneName => _workAreaTitle.isNotEmpty ? _workAreaTitle : 'غرب الرياض';

  // Visits lists (Real database data only)
  final List<StoreVisitModel> _allVisits = [];
  List<StoreVisitModel> get allVisits => _allVisits;

  // Visits assigned via a generated "مسار" (route_id + route_sequence) are
  // grouped together and ordered by their intended visiting sequence, so the
  // marketer walks the route in the geographically-sensible order the admin
  // generated -- instead of the default server (id) order, which can jumble
  // route stops with unrelated manually-scheduled visits.
  List<StoreVisitModel> get sortedVisits {
    final routed = _allVisits.where((v) => v.routeId != null).toList()
      ..sort((a, b) {
        final routeCompare = a.routeId!.compareTo(b.routeId!);
        if (routeCompare != 0) return routeCompare;
        return (a.routeSequence ?? 0).compareTo(b.routeSequence ?? 0);
      });
    final unrouted = _allVisits.where((v) => v.routeId == null).toList();
    return [...routed, ...unrouted];
  }

  // Straight-line distance between two consecutive route stops, for display
  // only (the real driving route is shown on the full map screen).
  double? distanceFromPreviousStopKm(StoreVisitModel visit, List<StoreVisitModel> displayList) {
    if (visit.routeId == null || visit.latitude == null || visit.longitude == null) return null;
    final index = displayList.indexWhere((v) => v.id == visit.id);
    if (index <= 0) return null;
    final previous = displayList[index - 1];
    if (previous.routeId != visit.routeId || previous.latitude == null || previous.longitude == null) return null;

    final meters = Geolocator.distanceBetween(
      previous.latitude!,
      previous.longitude!,
      visit.latitude!,
      visit.longitude!,
    );
    return meters / 1000.0;
  }

  // Commercial Register Verification State
  bool isVerifyingCr = false;
  Map<String, dynamic>? crVerificationResult;

  void clearCrVerification() {
    crVerificationResult = null;
    isVerifyingCr = false;
    update();
  }

  Future<bool> verifyCommercialRegister(String crNumber) async {
    final cleanCr = crNumber.replaceAll(RegExp(r'\D'), '');
    if (cleanCr.length != 10) {
      crVerificationResult = {
        'is_valid': false,
        'is_already_registered': false,
        'message': 'رقم السجل التجاري يجب أن يتكون من 10 أرقام صحيحة',
      };
      update();
      return false;
    }

    isVerifyingCr = true;
    crVerificationResult = null;
    update();

    try {
      if (Get.isRegistered<ApiClient>()) {
        final response = await Get.find<ApiClient>().postData(
          '/api/v1/customer/marketer/verify-cr',
          {'cr_number': cleanCr},
        );
        if (response.statusCode == 200 && response.body != null) {
          crVerificationResult = Map<String, dynamic>.from(response.body);
          if (crVerificationResult?['is_already_registered'] == true) {
            crVerificationResult!['is_valid'] = false;
            showCustomSnackBar(
              crVerificationResult!['message'] ?? 'السجل التجاري مسجل بالفعل لمتجر آخر',
              isError: true,
              showDuration: 4,
            );
            return false;
          } else {
            showCustomSnackBar(
              crVerificationResult!['message'] ?? 'السجل التجاري صالح ومتحقق منه وجاهز للربط',
              isError: false,
              showDuration: 2,
            );
            return true;
          }
        } else {
          final msg = response.body?['message'] ?? 'السجل التجاري مسجل مسبقاً أو غير صالح';
          crVerificationResult = {
            'is_valid': false,
            'is_already_registered': response.body?['is_already_registered'] ?? true,
            'message': msg,
          };
          showCustomSnackBar(msg.toString(), isError: true, showDuration: 4);
          return false;
        }
      } else {
        crVerificationResult = {
          'is_valid': true,
          'is_already_registered': false,
          'message': 'السجل التجاري صالح ومتحقق منه وجاهز للربط',
        };
        return true;
      }
    } catch (e) {
      crVerificationResult = {
        'is_valid': false,
        'is_already_registered': false,
        'message': 'تعذر التحقق من السجل التجاري في الوقت الحالي',
      };
      showCustomSnackBar('cr_verification_failed_try_later'.tr, isError: true);
      return false;
    } finally {
      isVerifyingCr = false;
      update();
    }
  }

  // Standardized Enum for Not Closing Reason
  NotClosingReason _selectedReasonEnum = NotClosingReason.needsTime;
  NotClosingReason get selectedReasonEnum => _selectedReasonEnum;

  void setSelectedReasonEnum(NotClosingReason reason) {
    _selectedReasonEnum = reason;
    _selectedClosingReason = reason.key;
    registerActivity();
    update();
  }

  // Merchant Promo Library State
  List<MerchantPromoModel> merchantPromos = [];
  bool isLoadingPromos = false;
  final Set<int> activatedPromoIds = {};

  Future<void> loadMerchantPromos({bool reload = false}) async {
    if (!reload && merchantPromos.isNotEmpty) return;
    isLoadingPromos = true;
    update();

    try {
      if (Get.isRegistered<ApiClient>()) {
        final response = await Get.find<ApiClient>().getData(
          '/api/v1/customer/marketer/promos',
          useEtag: false,
          headers: {'X-No-ETag': '1', 'Cache-Control': 'no-cache'},
        );
        if (response.statusCode == 200 && response.body != null) {
          final data = response.body['data'];
          if (data is List) {
            merchantPromos = data.map((item) => MerchantPromoModel.fromJson(item)).toList();
          }
        }
      }
    } catch (e) {
      debugPrint('Failed to load merchant promos from backend: $e');
    } finally {
      isLoadingPromos = false;
      update();
    }
  }

  Future<bool> activatePromoForStore({required int promoId, int? storeId, String? visitId}) async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        await Get.find<ApiClient>().postData('/api/v1/customer/marketer/promos/activate', {
          'promo_id': promoId,
          'store_id': storeId,
          'visit_id': visitId,
        });
      }
      activatedPromoIds.add(promoId);
      recordQaidhaActivatedReward();
      update();
      return true;
    } catch (_) {
      activatedPromoIds.add(promoId);
      recordQaidhaActivatedReward();
      update();
      return true;
    }
  }

  // Instant Reward Tracker State
  double contractSigningReward = 50.0;
  double qaidhaActivationReward = 30.0;
  double todayEarnings = 0.0;
  int todayContractsCount = 0;
  int todayQaidhaCount = 0;

  Future<void> loadRewardSettings() async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        final response = await Get.find<ApiClient>().getData('/api/v1/customer/marketer/reward-settings');
        if (response.statusCode == 200 && response.body != null) {
          final body = response.body;
          contractSigningReward = (body['contract_signing_reward'] != null)
              ? double.tryParse(body['contract_signing_reward'].toString()) ?? 50.0
              : 50.0;
          qaidhaActivationReward = (body['qaidha_activation_reward'] != null)
              ? double.tryParse(body['qaidha_activation_reward'].toString()) ?? 30.0
              : 30.0;
          todayEarnings = (body['today_earnings'] != null)
              ? double.tryParse(body['today_earnings'].toString()) ?? 0.0
              : 0.0;
          todayContractsCount = (body['today_contracts_count'] != null)
              ? int.tryParse(body['today_contracts_count'].toString()) ?? 0
              : 0;
          todayQaidhaCount = (body['today_qaidha_count'] != null)
              ? int.tryParse(body['today_qaidha_count'].toString()) ?? 0
              : 0;
          update();
        }
      }
    } catch (_) {}
  }

  void recordContractSignedReward() {
    todayContractsCount++;
    todayEarnings += contractSigningReward;
    update();
  }

  void recordQaidhaActivatedReward() {
    todayQaidhaCount++;
    todayEarnings += qaidhaActivationReward;
    update();
  }

  @override
  void onInit() {
    super.onInit();
    loadVisitRules();
    _attachVisitDraftListeners();
    loadVisits();
    loadRewardSettings();
    loadMerchantPromos();
  }

  // ------------------------------------------------------------------
  // Live distance: the server's distance_km is never computed (always 0),
  // so cards showed "0.0 كم". Compute it from the marketer's last known
  // GPS position to the store's coordinates instead.
  // ------------------------------------------------------------------
  Position? _lastKnownPosition;

  // ------------------------------------------------------------------
  // Real address / time / duration for visit cards (instead of
  // "لم يتم تحديد العنوان", a fixed 09:00 AM and a fixed 30 minutes).
  // ------------------------------------------------------------------
  final Map<String, String> _resolvedAddresses = {};
  final Set<String> _addressLookups = {};

  /// The visit's address; when the server has none but the store's GPS pin
  /// exists, reverse-geocode it once and cache the result.
  String addressFor(StoreVisitModel visit) {
    if (visit.address.trim().isNotEmpty) return visit.address;
    final cached = _resolvedAddresses[visit.id];
    if (cached != null && cached.isNotEmpty) return cached;
    if (visit.latitude != null && visit.longitude != null) {
      _resolveAddress(visit);
      return '${visit.latitude!.toStringAsFixed(5)}, ${visit.longitude!.toStringAsFixed(5)}';
    }
    return 'not_specified_address'.tr;
  }

  Future<void> _resolveAddress(StoreVisitModel visit) async {
    if (_addressLookups.contains(visit.id)) return;
    _addressLookups.add(visit.id);
    try {
      final marks = await geo.placemarkFromCoordinates(visit.latitude!, visit.longitude!);
      if (marks.isNotEmpty) {
        final p = marks.first;
        final parts = [p.street, p.subLocality, p.locality]
            .where((e) => e != null && e.trim().isNotEmpty)
            .map((e) => e!.trim())
            .toSet()
            .toList();
        if (parts.isNotEmpty) {
          _resolvedAddresses[visit.id] = parts.join('، ');
          update();
        }
      }
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] reverse geocode failed for ${visit.id}: $e');
    }
  }

  /// Time to show for a visit: the scheduled follow-up time when one exists,
  /// otherwise the real start time, otherwise the planned time slot.
  String visitTimeText(StoreVisitModel visit) {
    final DateTime? t = (visit.visitStatus == StoreVisitStatus.followUp && visit.nextFollowUpDate != null)
        ? visit.nextFollowUpDate
        : (visit.startedAt ?? visit.nextFollowUpDate);
    if (t != null) {
      final local = t.isUtc ? t.toLocal() : t;
      return DateFormat('d/M  h:mm a').format(local);
    }
    return visit.localizedTimeSlot.isNotEmpty ? visit.localizedTimeSlot : '-';
  }

  /// Real visit duration in minutes, or null when the visit has none yet.
  int? visitDurationMinutes(StoreVisitModel visit) {
    if (visit.durationMinutes > 0) return visit.durationMinutes;
    if (visit.startedAt != null && visit.completedAt != null) {
      final m = visit.completedAt!.difference(visit.startedAt!).inMinutes;
      return m > 0 ? m : null;
    }
    return null;
  }

  Future<void> refreshLastKnownPosition() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
          ).timeout(const Duration(seconds: 8));
      _lastKnownPosition = pos;
      update();
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] refreshLastKnownPosition: $e');
    }
  }

  /// Distance (km) from the marketer to the store, or null when unknown.
  double? liveDistanceKm(StoreVisitModel visit) {
    final pos = _lastKnownPosition;
    if (pos == null || visit.latitude == null || visit.longitude == null) {
      return visit.distanceKm > 0 ? visit.distanceKm : null;
    }
    return Geolocator.distanceBetween(pos.latitude, pos.longitude, visit.latitude!, visit.longitude!) / 1000.0;
  }

  /// Display text for a visit's distance: "1.2" or "-" when unknown.
  String distanceText(StoreVisitModel visit) {
    final km = liveDistanceKm(visit);
    return km == null ? '-' : km.toStringAsFixed(1);
  }

  Future<void> loadVisits({bool notify = true}) async {
    refreshLastKnownPosition();
    isLoading = true;
    if (notify) update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(
          AppConstants.marketerVisitsUri,
          useEtag: false,
          headers: {'X-No-ETag': '1', 'Cache-Control': 'no-cache'},
        );
        debugPrint('🔍 [StoreVisitsController] loadVisits status: ${res.statusCode}, hasBody: ${res.body != null}');
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          final list = res.body['data']['visits'];
          _allVisits.clear();
          if (list is List && list.isNotEmpty) {
            for (var item in list) {
              _allVisits.add(StoreVisitModel.fromJson(Map<String, dynamic>.from(item)));
            }
          }
          debugPrint('✅ [StoreVisitsController] Loaded ${_allVisits.length} visits successfully');
          _syncActiveVisitWithServer();
          isLoading = false;
          if (notify) update();
          return;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadVisits error: $e');
    }
    isLoading = false;
    if (notify) update();
  }

  /// The server is the source of truth for the open visit: after a restart
  /// (call, app killed) the open visit is resumed with its real elapsed time,
  /// and a visit the server already closed (auto-close / shift end) is
  /// dropped instead of showing as "in progress" forever.
  void _syncActiveVisitWithServer() {
    StoreVisitModel? serverOpen;
    for (final v in _allVisits) {
      if (v.visitStatus == StoreVisitStatus.inProgress && v.startedAt != null) {
        serverOpen = v;
        break;
      }
    }
    if (_activeVisit != null) {
      final stillOpen = serverOpen != null && serverOpen.id == _activeVisit!.id;
      if (!stillOpen && _activeVisit!.startedAt != null) {
        _visitTimer?.cancel();
        _activeVisit = null;
        _elapsedVisitSeconds = 0;
      }
    }
    if (_activeVisit == null && serverOpen != null) {
      resumeVisit(serverOpen);
    }
  }

  /// Elapsed time of the open visit, always derived from its start time so a
  /// phone call, backgrounding or an app restart can never reset or pause it.
  int _wallClockElapsed(int fallback) {
    final startedAt = _activeVisit?.startedAt;
    if (startedAt == null) return fallback;
    final diff = DateTime.now().difference(startedAt).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  // Shared store pool for the marketer's own locked zone (قاعدة المحلات).
  List<MarketerLeadModel> availableLeads = [];
  bool isLoadingLeads = false;
  int? claimingLeadId;

  Future<void> loadAvailableLeads() async {
    isLoadingLeads = true;
    update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(
          AppConstants.marketerLeadsUri,
          useEtag: false,
          headers: {'X-No-ETag': '1', 'Cache-Control': 'no-cache'},
        );
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          final list = res.body['data']['leads'];
          availableLeads = (list is List)
              ? list.map((item) => MarketerLeadModel.fromJson(Map<String, dynamic>.from(item))).toList()
              : [];
        } else {
          final msg = res.body?['message']?.toString();
          if (msg != null && msg.isNotEmpty) {
            showCustomSnackBar(msg, isError: true);
          }
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadAvailableLeads error: $e');
    } finally {
      isLoadingLeads = false;
      update();
    }
  }

  // Claims a shared-pool store for this marketer and opens today's visit for
  // it. If another marketer claimed it a moment earlier, the backend's
  // conditional update returns 409 and we surface that as a clear notice
  // instead of silently failing, then refresh the list so it drops out.
  Future<StoreVisitModel?> claimLead(MarketerLeadModel lead) async {
    claimingLeadId = lead.id;
    update();
    try {
      if (!Get.isRegistered<ApiClient>()) return null;

      final res = await Get.find<ApiClient>().postData(
        '${AppConstants.marketerLeadsUri}/${lead.id}/claim',
        {},
      );

      if (res.statusCode == 200 && res.body != null && res.body['data']?['visit'] != null) {
        final visit = StoreVisitModel.fromJson(Map<String, dynamic>.from(res.body['data']['visit']));
        final index = _allVisits.indexWhere((v) => v.id == visit.id);
        if (index != -1) {
          _allVisits[index] = visit;
        } else {
          _allVisits.add(visit);
        }
        availableLeads.removeWhere((l) => l.id == lead.id);
        showCustomSnackBar('store_claimed_success'.tr, isError: false);
        return visit;
      }

      if (res.statusCode == 409) {
        final msg = res.body?['message']?.toString() ?? 'store_already_claimed'.tr;
        showCustomSnackBar(msg, isError: true, showDuration: 4);
        availableLeads.removeWhere((l) => l.id == lead.id);
        return null;
      }

      final errorMsg = res.body?['message']?.toString() ?? 'store_already_claimed'.tr;
      showCustomSnackBar(errorMsg, isError: true, showDuration: 4);
      return null;
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] claimLead error: $e');
      showCustomSnackBar('server_connection_failed'.tr, isError: true);
      return null;
    } finally {
      claimingLeadId = null;
      update();
    }
  }

  // ---------------------------------------------------------------------------
  // Auto-save of the in-progress visit form. Everything typed is kept on the
  // device per visit and restored when the visit is resumed, so closing the
  // app mid-visit no longer loses the manager name / CR / notes.
  // ---------------------------------------------------------------------------
  Timer? _draftSaveTimer;
  bool _restoringDraft = false;

  Map<String, TextEditingController> get _draftFields => {
        'store_name': storeNameController,
        'manager_name': managerNameController,
        'phone': phoneController,
        'openings': openingsController,
        'cr_number': crNumberController,
        'cr_refused_reason': crRefusedReasonController,
        'visit_notes': visitNotesController,
        'decision_maker_name': decisionMakerNameController,
        'decision_maker_phone': decisionMakerPhoneController,
        'commitments': commitmentsController,
        'other_reason': otherReasonController,
        'obstacles': obstaclesController,
        'confidential_notes': confidentialNotesController,
      };

  void _attachVisitDraftListeners() {
    for (final c in _draftFields.values) {
      c.addListener(_scheduleVisitDraftSave);
    }
  }

  void _scheduleVisitDraftSave() {
    if (_restoringDraft || _activeVisit == null) return;
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 600), saveVisitDraftNow);
  }

  /// Also called when the app goes to background, so nothing is lost.
  Future<void> saveVisitDraftNow() async {
    final visit = _activeVisit;
    if (visit == null) return;
    final values = <String, dynamic>{
      for (final e in _draftFields.entries) e.key: e.value.text,
      'cr_refused': _crRefused,
      'contact_refused': _contactRefused,
      'front_image_path': _frontImagePath,
      'inside_image_path': _insideImagePath,
    };
    _syncDraftToServer(visit);
    try {
      await VisitDraftStore.save(visit.id, values);
    } catch (e) {
      debugPrint('[StoreVisitsController] draft save failed: $e');
    }
  }

  DateTime? _lastServerDraftAt;
  Timer? _serverDraftTimer;

  /// At most one upload every 15 s; the last change is always sent.
  void _syncDraftToServer(StoreVisitModel visit) {
    if (!Get.isRegistered<ApiClient>() || visit.visitStatus != StoreVisitStatus.inProgress) return;
    final since = _lastServerDraftAt == null ? null : DateTime.now().difference(_lastServerDraftAt!);
    _serverDraftTimer?.cancel();
    final wait = (since == null || since.inSeconds >= 15) ? Duration.zero : Duration(seconds: 15 - since.inSeconds);
    _serverDraftTimer = Timer(wait, () {
      if (_activeVisit?.id != visit.id) return;
      _lastServerDraftAt = DateTime.now();
      Get.find<ApiClient>().postData(
        '${AppConstants.marketerVisitsUri}/${visit.id}/draft',
        {
          'manager_name': managerNameController.text.trim(),
          'phone': phoneController.text.trim(),
          'visit_notes': visitNotesController.text.trim(),
          'pipeline_step': _selectedPipelineStep.apiValue,
          'interest_status': _selectedInterestStatus,
          'closing_reason': _selectedClosingReason ?? '',
          'closing_reason_other_details': otherReasonController.text.trim(),
          'obstacles_notes': obstaclesController.text.trim(),
          'next_follow_up_commitments': commitmentsController.text.trim(),
          'cr_number': crNumberController.text.trim(),
          'cr_refused': _crRefused ? '1' : '0',
          'cr_refused_reason': crRefusedReasonController.text.trim(),
          'contact_refused': _contactRefused ? '1' : '0',
          'decision_maker_name': decisionMakerNameController.text.trim(),
          'decision_maker_phone': decisionMakerPhoneController.text.trim(),
          'openings_count': openingsController.text.trim(),
        },
        handleError: false,
      ).catchError((e) {
        debugPrint('⚠️ [StoreVisitsController] server draft: $e');
        return Response(statusCode: 0);
      });
    });
  }

  Future<void> _restoreVisitDraft(String visitId) async {
    Map<String, dynamic>? draft;
    try {
      draft = await VisitDraftStore.load(visitId);
    } catch (_) {
      draft = null;
    }
    if (draft == null || _activeVisit?.id != visitId) return;
    _restoringDraft = true;
    try {
      _draftFields.forEach((key, controller) {
        final v = draft![key];
        if (v is String && v.trim().isNotEmpty && controller.text != v) controller.text = v;
      });
      if (draft['cr_refused'] == true) _crRefused = true;
      if (draft['contact_refused'] == true) _contactRefused = true;
      // Only reuse photos that still exist on this device.
      final front = draft['front_image_path'];
      if (front is String && front.isNotEmpty && File(front).existsSync()) {
        _frontImagePath = front;
        _frontPhotoCapturedTime ??= DateTime.now();
      }
      final inside = draft['inside_image_path'];
      if (inside is String && inside.isNotEmpty && File(inside).existsSync()) {
        _insideImagePath = inside;
        _insidePhotoCapturedTime ??= DateTime.now();
      }
    } finally {
      _restoringDraft = false;
    }
    update();
  }

  @override
  void onClose() {
    _draftSaveTimer?.cancel();
    _serverDraftTimer?.cancel();
    _visitTimer?.cancel();
    storeNameController.dispose();
    managerNameController.dispose();
    phoneController.dispose();
    openingsController.dispose();
    crNumberController.dispose();
    visitNotesController.dispose();
    nextAppointmentController.dispose();
    commitmentsController.dispose();
    obstaclesController.dispose();
    otherReasonController.dispose();
    confidentialNotesController.dispose();
    reasonNotMetController.dispose();
    reasonRejectedController.dispose();
    reasonDisqualifiedController.dispose();
    confidentialTitleController.dispose();
    super.onClose();
  }

  void selectFilterTab(int index) {
    _selectedFilterIndex = index;
    update();
  }

  List<StoreVisitModel> get filteredVisits {
    switch (_selectedFilterIndex) {
      case 1:
        return _allVisits.where((v) => v.visitStatus == StoreVisitStatus.scheduled).toList();
      case 2:
        return _allVisits.where((v) => v.visitStatus == StoreVisitStatus.completed).toList();
      case 3:
        return _allVisits.where((v) => v.visitStatus == StoreVisitStatus.followUp).toList();
      case 0:
      default:
        return _allVisits;
    }
  }

  int get scheduledCount => _allVisits.where((v) => v.visitStatus == StoreVisitStatus.scheduled).length;
  int get completedCount => _allVisits.where((v) => v.visitStatus == StoreVisitStatus.completed).length;
  int get followUpCount => _allVisits.where((v) => v.visitStatus == StoreVisitStatus.followUp).length;
  int get inProgressCount => _allVisits.where((v) => v.visitStatus == StoreVisitStatus.inProgress).length;

  int get completedVisitsCount => completedCount;
  int get qualifiedVisitsCount => _allVisits.where((v) => v.isQualifiedOutcome).length;
  int get followUpVisitsCount => followUpCount;
  int get scheduledVisitsCount => scheduledCount;
  int get totalVisitsCount => _allVisits.length;
  double get dailyProgressPercentage => (qualifiedVisitsCount / dailyTargetVisits).clamp(0.0, 1.0);

  void setFilterIndex(int index) {
    setFilterIndexTab(index);
  }

  void setFilterIndexTab(int index) {
    _selectedFilterIndex = index;
    update();
  }

  // Validation check before starting any visit
  /// Another visit that is currently in progress, if any.
  StoreVisitModel? openVisitOtherThan(String visitId) {
    if (_activeVisit != null &&
        _activeVisit!.id != visitId &&
        _activeVisit!.visitStatus == StoreVisitStatus.inProgress) {
      return _activeVisit;
    }
    for (final v in _allVisits) {
      if (v.id != visitId && v.visitStatus == StoreVisitStatus.inProgress) return v;
    }
    return null;
  }

  bool canStartVisit({bool showWarning = true}) {
    if (Get.isRegistered<EmployeeShiftController>()) {
      final shiftCtrl = Get.find<EmployeeShiftController>();
      if (shiftCtrl.status != ShiftStatus.active) {
        if (showWarning) {
          showCustomSnackBar(
            'يرجى تسجيل الحضور وبدء الدوام الرسمي أولاً من الشاشة الرئيسية لبدء الزيارات الميدانية.',
            isError: true,
            showDuration: 4,
          );
        }
        return false;
      }
    }
    return true;
  }

  /// Signboard photo captured to approve the store before the visit itself
  /// starts (distinct from [_frontImagePath], which the finish-visit flow
  /// reuses for its own storefront photo field).
  String? _storeApprovalPhotoPath;
  String? get storeApprovalPhotoPath => _storeApprovalPhotoPath;

  Future<void> captureStoreApprovalPhoto({bool fromGallery = false}) async {
    registerActivity();
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera, // camera only: gallery uploads are not accepted as visit proof
        imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (photo != null) {
        _storeApprovalPhotoPath = photo.path;
        update();
      }
    } catch (e) {
      debugPrint('Store approval photo capture error: $e');
      if (!fromGallery) {
        debugPrint('Falling back to gallery...');
        try {
          final XFile? photo = await _picker.pickImage(
            source: ImageSource.camera,
            imageQuality: 70,
            maxWidth: 1600,
            maxHeight: 1600,
          );
          if (photo != null) {
            _storeApprovalPhotoPath = photo.path;
            update();
          }
        } catch (e2) {
          debugPrint('Gallery fallback error: $e2');
        }
      }
    }
  }

  void clearStoreApprovalPhoto() {
    _storeApprovalPhotoPath = null;
    update();
  }

  /// Current GPS fix used to approve the store, separate from the
  /// background location-ping stream the shift already runs.
  Future<Position?> captureStoreApprovalLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        showCustomSnackBar('location_permission_required_for_this_action'.tr, isError: true, showDuration: 4);
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
      );
    } catch (e) {
      debugPrint('Store approval location error: $e');
      showCustomSnackBar('تعذر تحديد موقعك الحالي. يرجى تفعيل خدمة الموقع والمحاولة مرة أخرى.', isError: true, showDuration: 4);
      return null;
    }
  }

  // Start a store visit with exception handling & null safety guards.
  // isFreshStart visits must first be "approved" with a signboard photo
  // (storeApprovalPhotoPath) and a GPS fix (approvalPosition) -- the server
  // rejects a fresh start without both, so the caller must capture these via
  // captureStoreApprovalPhoto()/captureStoreApprovalLocation() first.
  Future<bool> startVisit(StoreVisitModel visit, {LatLng? approvalPosition}) async {
    if (!canStartVisit(showWarning: true)) {
      return false;
    }

    // One open visit at a time: resuming the same visit is fine, opening a
    // second one while another is still in progress is not (the backend
    // enforces this too and returns VISIT_ALREADY_OPEN).
    final StoreVisitModel? otherOpenVisit = openVisitOtherThan(visit.id);
    if (otherOpenVisit != null) {
      showCustomSnackBar(
        'visit_already_open_close_first'.trParams({'store': otherOpenVisit.storeName}),
        isError: true,
        showDuration: 4,
      );
      return false;
    }

    final isFreshStart = visit.startedAt == null;
    if (isFreshStart && (_storeApprovalPhotoPath == null || approvalPosition == null)) {
      showCustomSnackBar(
        'يجب تصوير لوحة المحل وتأكيد الموقع لاعتماده قبل بدء الزيارة.',
        isError: true,
        showDuration: 4,
      );
      return false;
    }

    try {
      final now = DateTime.now();
      final startedAt = visit.startedAt ?? now;

      _activeVisit = visit.copyWith(
        visitStatus: StoreVisitStatus.inProgress,
        startedAt: startedAt,
      );

      // Populate controllers safely
      storeNameController.text = visit.storeName;
      managerNameController.text = visit.managerName;
      phoneController.text = visit.phone;
      openingsController.text = visit.openingsCount.toString();
      crNumberController.text = visit.crNumber;
      _loadCrRefusal(visit);
      visitNotesController.text = visit.visitNotes ?? '';
      _contactRefused = visit.contactRefused;
      _selectedPipelineStep = visit.pipelineStep;
      _frontImagePath = visit.frontImagePath;
      _insideImagePath = visit.insideImagePath;
      final initialObstacle = visit.obstaclesNotes;
      if (initialObstacle != null && initialObstacle.isNotEmpty) {
        if (predefinedObstacles.contains(initialObstacle)) {
          _selectedObstacle = initialObstacle;
          otherReasonController.clear();
        } else {
          _selectedObstacle = 'سبب آخر';
          otherReasonController.text = initialObstacle;
        }
        obstaclesController.text = initialObstacle;
      } else {
        _selectedObstacle = null;
        otherReasonController.clear();
        obstaclesController.clear();
      }
      _selectedClosingReason = visit.closingReason;
      reasonNotMetController.clear();
      reasonRejectedController.clear();
      reasonDisqualifiedController.clear();
      confidentialTitleController.clear();
      _selectedInterestStatus = 'interested';
      _frontPhotoCapturedTime = visit.frontImagePath != null ? DateTime.now() : null;
      _insidePhotoCapturedTime = visit.insideImagePath != null ? DateTime.now() : null;

      _isAutoExtended = visitExtensionEnabled && visit.isExtended;
      _extensionMinutes = visitExtensionEnabled ? visit.extendedMinutes : 0;

      final diff = now.difference(startedAt).inSeconds;
      _elapsedVisitSeconds = diff < 0 ? 0 : diff;
      _inactivitySeconds = 0;

      // Update in all visits list immediately
      final index = _allVisits.indexWhere((v) => v.id == visit.id);
      if (index != -1) {
        _allVisits[index] = _activeVisit!;
      }

      _startVisitTimer();
      update();
      _restoreVisitDraft(visit.id);

      // Call backend API with safety check
      if (Get.isRegistered<ApiClient>()) {
        final res = isFreshStart
            ? await Get.find<ApiClient>().postMultipartData(
                '${AppConstants.marketerVisitsUri}/${visit.id}/start',
                {
                  'latitude': approvalPosition!.latitude.toString(),
                  'longitude': approvalPosition.longitude.toString(),
                },
                [MultipartBody('front_image', XFile(_storeApprovalPhotoPath!))],
              )
            : await Get.find<ApiClient>().postData(
                '${AppConstants.marketerVisitsUri}/${visit.id}/start',
                {},
              );
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          _storeApprovalPhotoPath = null;
          final visitData = res.body['data']['visit'];
          if (visitData != null && visitData['started_at'] != null) {
            final serverStartedAt = DateTime.tryParse(visitData['started_at'].toString());
            if (serverStartedAt != null && _activeVisit != null) {
              _activeVisit = _activeVisit!.copyWith(startedAt: serverStartedAt);
              final sDiff = DateTime.now().difference(serverStartedAt).inSeconds;
              _elapsedVisitSeconds = sDiff < 0 ? 0 : sDiff;
              update();
            }
          }
          showCustomSnackBar(
            'تم بدء الزيارة بنجاح وتفعيل العداد والموقع',
            isError: false,
            showDuration: 2,
          );
          return true;
        } else {
          // Server error / rejection (e.g. shift not active)
          final errorMsg = res.body?['message'] ?? 'يجب تسجيل الحضور وبدء الدوام الرسمي أولاً قبل بدء أي زيارة ميدانية.';
          _visitTimer?.cancel();
          _activeVisit = null;
          // The visit was optimistically marked in progress above; undo that
          // so a rejected start (e.g. VISIT_ALREADY_OPEN) doesn't leave a
          // phantom open visit in the list.
          final rejectedIndex = _allVisits.indexWhere((v) => v.id == visit.id);
          if (rejectedIndex != -1) {
            _allVisits[rejectedIndex] = visit;
          }
          update();
          showCustomSnackBar(errorMsg.toString(), isError: true, showDuration: 4);
          return false;
        }
      }

      showCustomSnackBar(
        'تم بدء الزيارة بنجاح وتفعيل العداد والموقع',
        isError: false,
        showDuration: 2,
      );
      return true;
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] startVisit api error: $e');
      _visitTimer?.cancel();
      _activeVisit = null;
      update();
      showCustomSnackBar(
        'حدث خطأ غير متوقع أثناء بدء الزيارة. يرجى التأكد من تسجيل الدوام والمحاولة مرة أخرى.',
        isError: true,
        showDuration: 4,
      );
      return false;
    }
  }

  /// New field-discovery flow: the marketer types the store name and sets
  /// their own location (no pre-loaded candidate list), photographs the
  /// signboard, and the visit is created already started in one call. See
  /// AddFieldVisitScreen for the entry point.
  Future<StoreVisitModel?> createAndStartVisit({
    required String storeName,
    required LatLng position,
    String? address,
    Position? gpsFix,
  }) async {
    if (!canStartVisit(showWarning: true)) return null;
    if (_storeApprovalPhotoPath == null) {
      showCustomSnackBar('يجب تصوير لوحة المحل لاعتماده قبل بدء الزيارة.', isError: true, showDuration: 4);
      return null;
    }

    try {
      final res = await Get.find<ApiClient>().postMultipartData(
        '${AppConstants.marketerVisitsUri}/store',
        {
          'store_name': storeName,
          'latitude': position.latitude.toString(),
          'longitude': position.longitude.toString(),
          if (address != null && address.isNotEmpty) 'address': address,
          if (gpsFix != null) 'gps_latitude': gpsFix.latitude.toString(),
          if (gpsFix != null) 'gps_longitude': gpsFix.longitude.toString(),
          if (gpsFix != null) 'gps_accuracy': gpsFix.accuracy.toStringAsFixed(0),
          if (gpsFix != null) 'gps_age_s': DateTime.now().difference(gpsFix.timestamp).inSeconds.abs().toString(),
        },
        [MultipartBody('front_image', XFile(_storeApprovalPhotoPath!))],
        handleError: false,
      );

      if (res.statusCode == 200 && res.body != null && res.body['data'] != null && res.body['data']['visit'] != null) {
        _storeApprovalPhotoPath = null;
        final visit = StoreVisitModel.fromJson(res.body['data']['visit']);
        _activeVisit = visit;
        _allVisits.add(visit);
        _elapsedVisitSeconds = 0;
        _inactivitySeconds = 0;
        storeNameController.text = visit.storeName;
        managerNameController.clear();
        phoneController.clear();
        openingsController.text = '1';
        crNumberController.clear();
        visitNotesController.clear();
        _contactRefused = false;
        _selectedPipelineStep = visit.pipelineStep;
        _frontImagePath = visit.frontImagePath;
        _insideImagePath = null;
        _selectedObstacle = null;
        otherReasonController.clear();
        obstaclesController.clear();
        _selectedClosingReason = null;
        reasonNotMetController.clear();
        reasonRejectedController.clear();
        reasonDisqualifiedController.clear();
        confidentialTitleController.clear();
        _selectedInterestStatus = 'interested';
        _frontPhotoCapturedTime = DateTime.now();
        _insidePhotoCapturedTime = null;
        _isAutoExtended = false;
        _extensionMinutes = 0;
        _startVisitTimer();
        update();
        showCustomSnackBar('تم اعتماد المحل وبدء الزيارة بنجاح', isError: false, showDuration: 2);
        return visit;
      }

      final errorMsg = res.body?['message'] ?? 'تعذر اعتماد المحل، يرجى المحاولة مرة أخرى.';
      showCustomSnackBar(errorMsg.toString(), isError: true, showDuration: 4);
      return null;
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] createAndStartVisit error: $e');
      showCustomSnackBar('حدث خطأ غير متوقع أثناء اعتماد المحل. يرجى المحاولة مرة أخرى.', isError: true, showDuration: 4);
      return null;
    }
  }

  // Nearby candidate businesses list -- fetched for potential future use
  // (e.g. the admin-assigned-area suggestion flow); not currently wired
  // into any screen, since the marketer picks/types the store themselves
  // via AddFieldVisitScreen. See that screen for the actual entry point.
  List<Map<String, dynamic>> _nearbyLeads = [];
  List<Map<String, dynamic>> get nearbyLeads => _nearbyLeads;

  bool _isLoadingLeads = false;
  bool get isLoadingNearbyLeads => _isLoadingLeads;

  // The chain anchor: once the rep picks a store to visit, every following
  // suggestion is measured from THAT store instead of live GPS, so the
  // route walks naturally from one nearby place to the next rather than
  // jumping back to wherever the rep is physically standing. Resets to
  // live GPS at the start of a fresh day/shift (controller is recreated).
  double? _chainLat;
  double? _chainLng;

  /// Resolves the point to measure "nearby" from: the last visited store
  /// once one exists in this session, otherwise the rep's live GPS.
  Future<({double lat, double lng})?> _resolveReferencePoint() async {
    if (_chainLat != null && _chainLng != null) {
      return (lat: _chainLat!, lng: _chainLng!);
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
      return null;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(const Duration(seconds: 10));
    return (lat: position.latitude, lng: position.longitude);
  }

  Future<void> loadNearbyLeads({int limit = 15}) async {
    _isLoadingLeads = true;
    update();
    try {
      final point = await _resolveReferencePoint();
      if (point == null) {
        _nearbyLeads = [];
        return;
      }

      if (!Get.isRegistered<ApiClient>()) return;
      final res = await Get.find<ApiClient>().getData(
        '/api/v1/customer/marketer/leads/nearby'
            '?latitude=${point.lat}&longitude=${point.lng}&limit=$limit',
        useEtag: false,
      );
      if (res.statusCode == 200 && res.body != null) {
        final leads = res.body['data']?['leads'];
        if (leads is List) {
          _nearbyLeads = leads.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadNearbyLeads error: $e');
    } finally {
      _isLoadingLeads = false;
      update();
    }
  }

  // Manual picker: neighborhood -> store list (step 1 then step 2).
  List<Map<String, dynamic>> _neighborhoods = [];
  List<Map<String, dynamic>> get neighborhoods => _neighborhoods;
  bool _isLoadingNeighborhoods = false;
  bool get isLoadingNeighborhoods => _isLoadingNeighborhoods;

  Future<void> loadNeighborhoods() async {
    _isLoadingNeighborhoods = true;
    update();
    try {
      if (!Get.isRegistered<ApiClient>()) return;
      final res = await Get.find<ApiClient>().getData(
        '/api/v1/customer/marketer/leads/neighborhoods',
        useEtag: false,
      );
      if (res.statusCode == 200 && res.body != null) {
        final list = res.body['data']?['neighborhoods'];
        if (list is List) {
          _neighborhoods = list.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadNeighborhoods error: $e');
    } finally {
      _isLoadingNeighborhoods = false;
      update();
    }
  }

  List<Map<String, dynamic>> _neighborhoodLeads = [];
  List<Map<String, dynamic>> get neighborhoodLeads => _neighborhoodLeads;
  bool _isLoadingNeighborhoodLeads = false;
  bool get isLoadingNeighborhoodLeads => _isLoadingNeighborhoodLeads;

  /// Every business in [neighborhood] -- available AND already-claimed, so
  /// the rep can see "someone already visited this one" instead of it just
  /// vanishing. Sorted by distance when location is available.
  Future<void> loadLeadsForNeighborhood(String neighborhood) async {
    _isLoadingNeighborhoodLeads = true;
    update();
    try {
      String query = 'neighborhood=${Uri.encodeQueryComponent(neighborhood)}';
      try {
        final point = await _resolveReferencePoint();
        if (point != null) {
          query += '&latitude=${point.lat}&longitude=${point.lng}';
        }
      } catch (_) {
        // Location unavailable -- list still loads, just unsorted.
      }

      if (!Get.isRegistered<ApiClient>()) return;
      final res = await Get.find<ApiClient>().getData(
        '/api/v1/customer/marketer/leads/by-neighborhood?$query',
        useEtag: false,
      );
      if (res.statusCode == 200 && res.body != null) {
        final list = res.body['data']?['leads'];
        if (list is List) {
          _neighborhoodLeads = list.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadLeadsForNeighborhood error: $e');
    } finally {
      _isLoadingNeighborhoodLeads = false;
      update();
    }
  }

  /// Looks up the nearest not-yet-claimed candidate business from the
  /// pre-loaded area leads list. Returns null if location isn't available,
  /// the request fails, or there's nothing nearby to suggest.
  Future<Map<String, dynamic>?> fetchNearestLead() async {
    try {
      final point = await _resolveReferencePoint();
      if (point == null) return null;

      if (!Get.isRegistered<ApiClient>()) return null;
      final res = await Get.find<ApiClient>().getData(
        '/api/v1/customer/marketer/leads/nearby'
            '?latitude=${point.lat}&longitude=${point.lng}',
        useEtag: false,
      );
      if (res.statusCode == 200 && res.body != null) {
        final leads = res.body['data']?['leads'];
        if (leads is List && leads.isNotEmpty) {
          return Map<String, dynamic>.from(leads.first);
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] fetchNearestLead error: $e');
    }
    return null;
  }

  /// Creates a visit record from a suggested lead, then starts it exactly
  /// like any other visit (same timer/prefill/API flow as [startVisit]).
  Future<bool> startVisitFromLead(Map<String, dynamic> lead) async {
    try {
      if (!Get.isRegistered<ApiClient>()) return false;
      final res = await Get.find<ApiClient>().postData(
        '${AppConstants.marketerVisitsUri}/store',
        {
          'lead_id': lead['id'],
          'store_name': lead['name'],
          'address': lead['address'],
          'latitude': lead['latitude'],
          'longitude': lead['longitude'],
          'visit_status': 'scheduled',
        },
      );
      if (res.statusCode != 200 || res.body == null || res.body['data']?['id'] == null) {
        final msg = res.body?['message']?.toString() ?? 'تعذّر إنشاء الزيارة، حاول مرة أخرى';
        showCustomSnackBar(msg, isError: true);
        return false;
      }
      final newVisit = StoreVisitModel(
        id: res.body['data']['id'].toString(),
        storeName: lead['name']?.toString() ?? '',
        managerName: '',
        phone: '',
        address: lead['address']?.toString() ?? '',
        latitude: (lead['latitude'] as num?)?.toDouble(),
        longitude: (lead['longitude'] as num?)?.toDouble(),
        category: '',
        distanceKm: (lead['distance_km'] as num?)?.toDouble() ?? 0,
        timeSlot: '',
      );
      _allVisits.add(newVisit);
      _nearbyLeads.removeWhere((l) => l['id'] == lead['id']);

      // Chain the next suggestions off THIS store instead of live GPS, then
      // refresh the list in the background so it's ready by the time the
      // rep finishes this visit and comes back for the next one.
      if (newVisit.latitude != null && newVisit.longitude != null) {
        _chainLat = newVisit.latitude;
        _chainLng = newVisit.longitude;
        unawaited(loadNearbyLeads());
      }

      update();
      return startVisit(newVisit);
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] startVisitFromLead error: $e');
      return false;
    }
  }

  // Resume an existing in-progress visit
  void resumeVisit(StoreVisitModel visit) {
    _activeVisit = visit.copyWith(visitStatus: StoreVisitStatus.inProgress);
    storeNameController.text = visit.storeName;
    managerNameController.text = visit.managerName;
    phoneController.text = visit.phone;
    openingsController.text = visit.openingsCount.toString();
    crNumberController.text = visit.crNumber;
    _loadCrRefusal(visit);
    visitNotesController.text = visit.visitNotes ?? '';
    _contactRefused = visit.contactRefused;
    decisionMakerNameController.text = visit.decisionMakerName ?? '';
    decisionMakerPhoneController.text = visit.decisionMakerPhone ?? '';
    _selectedDecisionMakerBestTime = visit.decisionMakerBestTime;
    _selectedInterviewedPersonRole = visit.interviewedPersonRole;
    _selectedPipelineStep = visit.pipelineStep;
    _frontImagePath = visit.frontImagePath;
    _insideImagePath = visit.insideImagePath;
    final resumeObstacle = visit.obstaclesNotes;
    if (resumeObstacle != null && resumeObstacle.isNotEmpty) {
      if (predefinedObstacles.contains(resumeObstacle)) {
        _selectedObstacle = resumeObstacle;
        otherReasonController.clear();
      } else {
        _selectedObstacle = 'سبب آخر';
        otherReasonController.text = resumeObstacle;
      }
      obstaclesController.text = resumeObstacle;
    } else {
      _selectedObstacle = null;
      otherReasonController.clear();
      obstaclesController.clear();
    }
    _selectedClosingReason = visit.closingReason;
    if (visit.interestStatus != null && visit.interestStatus!.isNotEmpty) {
      _selectedInterestStatus = visit.interestStatus!;
    }
    _selectedFollowUpDate = visit.nextFollowUpDate;
    commitmentsController.text = visit.nextFollowUpCommitments ?? '';

    // Extension is disabled (Ali 2026-12-01: hard 20-minute cap) -> the stage
    // alone must never add minutes to the timer on the device.
    _isAutoExtended = visitExtensionEnabled &&
        (visit.isExtended ||
            visit.extendedMinutes > 0 ||
            visit.pipelineStep == StorePipelineStep.negotiating ||
            visit.pipelineStep == StorePipelineStep.contractSigned);
    _extensionMinutes = !visitExtensionEnabled
        ? 0
        : (visit.extendedMinutes > 0 ? visit.extendedMinutes : (_isAutoExtended ? autoExtensionMinutes : 0));

    final now = DateTime.now();
    final startedAt = visit.startedAt ?? now;
    final diff = now.difference(startedAt).inSeconds;
    _elapsedVisitSeconds = diff < 0 ? 0 : diff;
    _inactivitySeconds = 0;

    final index = _allVisits.indexWhere((v) => v.id == visit.id);
    if (index != -1) {
      _allVisits[index] = _activeVisit!;
    }

    _startVisitTimer();
    update();
    _restoreVisitDraft(visit.id);
  }

  void _startVisitTimer() {
    _visitTimer?.cancel();
    _visitTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _elapsedVisitSeconds = _wallClockElapsed(_elapsedVisitSeconds + 1);
      _inactivitySeconds++;

      // Trigger anti-fraud inactivity warnings if inactive for >= 10 minutes (bypassed in test/local mode)
      if (!AntiFraudAlertsController.disableInactivityAlertsInTest) {
        if (_inactivitySeconds == inactivityThresholdSeconds) {
          addAlertLog(
            title: 'first_warning'.tr,
            time: DateFormat('HH:mm a', 'ar').format(DateTime.now()),
            level: 1,
          );
          if (Get.isRegistered<AntiFraudAlertsController>()) {
            Get.find<AntiFraudAlertsController>().triggerAlert(AlertLevel.alert1);
          }
          _syncAlertToBackend(1, 'تنبيه أول', 'يبدو أنك لم تتحرك نحو المتجر المستهدف');
        } else if (_inactivitySeconds == inactivityThresholdSeconds + 180) { // +3 min
          addAlertLog(
            title: 'second_warning'.tr,
            time: DateFormat('HH:mm a', 'ar').format(DateTime.now()),
            level: 2,
          );
          if (Get.isRegistered<AntiFraudAlertsController>()) {
            Get.find<AntiFraudAlertsController>().triggerAlert(AlertLevel.alert2);
          }
          _syncAlertToBackend(2, 'تنبيه ثاني', 'لم يتم رصد تقدم كافٍ نحو المتجر');
        } else if (_inactivitySeconds == inactivityThresholdSeconds + 360) { // +6 min
          addAlertLog(
            title: 'third_warning'.tr,
            time: DateFormat('HH:mm a', 'ar').format(DateTime.now()),
            level: 3,
          );
          if (Get.isRegistered<AntiFraudAlertsController>()) {
            Get.find<AntiFraudAlertsController>().triggerAlert(AlertLevel.alert3);
          }
          _syncAlertToBackend(3, 'تنبيه ثالث', 'تم تسجيل عدم نشاط مستمر أثناء الجولة');
        } else if (_inactivitySeconds >= inactivityThresholdSeconds + 540) { // +9 min -> critical
          addAlertLog(
            title: 'critical_warning'.tr,
            time: DateFormat('HH:mm a', 'ar').format(DateTime.now()),
            level: 4,
          );
          if (Get.isRegistered<AntiFraudAlertsController>()) {
            Get.find<AntiFraudAlertsController>().triggerAlert(AlertLevel.criticalAlert4);
          }
          _syncAlertToBackend(4, 'تنبيه حرج', 'تم احتساب هذا الوقت خارج الدوام');
        }
      }

      update();
    });
  }

  void _syncAlertToBackend(int level, String title, String reason) async {
    if (_activeVisit == null) return;
    try {
      if (Get.isRegistered<ApiClient>()) {
        await Get.find<ApiClient>().postData(
          '${AppConstants.marketerVisitsUri}/${_activeVisit!.id}/alert',
          {'level': level, 'title': title, 'reason': reason},
        );
      }
    } catch (_) {}
  }

  // Reset inactivity counter whenever representative interacts with the form or moves
  void registerActivity() {
    _inactivitySeconds = 0;
    update();
  }

  String get formattedVisitTime {
    final minutes = (_elapsedVisitSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedVisitSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String get formattedRemainingTime {
    final rem = remainingVisitSeconds > 0 ? remainingVisitSeconds : 0;
    final minutes = (rem ~/ 60).toString().padLeft(2, '0');
    final seconds = (rem % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void setPipelineStep(StorePipelineStep step) {
    _selectedPipelineStep = step;
    registerActivity();

    // Management decision 2026-12-01: a visit is 20 minutes max with NO
    // extension (not even with confirmation) -- the server rejects
    // /extend with VISIT_EXTENSION_DISABLED, so the prompt is not offered.
    if (visitExtensionEnabled) {
      final isEligibleForAutoExtension = (step == StorePipelineStep.negotiating || step == StorePipelineStep.contractSigned);
      if (isEligibleForAutoExtension && !_isAutoExtended) {
        _confirmAndExtendVisit(step);
        return;
      }
    }
    update();
  }

  Future<void> _confirmAndExtendVisit(StorePipelineStep step) async {
    if (_isAutoExtended) return;
    final message = step == StorePipelineStep.contractSigned
        ? 'extend_visit_confirm_contract'.trParams({'minutes': '$autoExtensionMinutes'})
        : 'extend_visit_confirm_negotiation'.trParams({'minutes': '$autoExtensionMinutes'});
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('extend_visit_title'.tr),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: Text('cancel'.tr)),
          ElevatedButton(onPressed: () => Get.back(result: true), child: Text('extend_visit_confirm_btn'.tr)),
        ],
      ),
      barrierDismissible: false,
    );
    if (confirmed == true) {
      _applyAutoVisitExtension(step);
    } else {
      update();
    }
  }

  void _applyAutoVisitExtension(StorePipelineStep step) {
    if (_isAutoExtended) return;
    _isAutoExtended = true;
    _extensionMinutes = autoExtensionMinutes;

    if (_activeVisit != null) {
      _activeVisit = _activeVisit!.copyWith(
        isExtended: true,
        extendedMinutes: _extensionMinutes,
        pipelineStep: step,
      );
      final index = _allVisits.indexWhere((v) => v.id == _activeVisit!.id);
      if (index != -1) {
        _allVisits[index] = _activeVisit!;
      }

      _syncExtensionToBackend(step);
    }

    final message = step == StorePipelineStep.contractSigned
        ? 'auto_visit_extended_contract'.tr
        : 'auto_visit_extended_negotiation'.tr;

    Get.showSnackbar(GetSnackBar(
      message: message,
      duration: const Duration(seconds: 4),
      snackPosition: SnackPosition.TOP,
      backgroundColor: const Color(0xFF163E20),
      borderRadius: 12,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      icon: const Icon(Icons.timer_outlined, color: Color(0xFF30913F)),
      shouldIconPulse: true,
    ));

    update();
  }

  void _syncExtensionToBackend(StorePipelineStep step) async {
    if (_activeVisit == null) return;
    try {
      if (Get.isRegistered<ApiClient>()) {
        await Get.find<ApiClient>().postData(
          '${AppConstants.marketerVisitsUri}/${_activeVisit!.id}/extend',
          {
            'extended_minutes': autoExtensionMinutes,
            'reason': step.name,
            'pipeline_step': step.apiValue,
          },
        );
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] syncExtension error: $e');
    }
  }

  void setFollowUpDate(DateTime date) {
    _selectedFollowUpDate = date;
    registerActivity();
    update();
  }

  void setFollowUpTime(TimeOfDay time) {
    _selectedFollowUpTime = time;
    registerActivity();
    update();
  }

  // ------------------------------------------------------------------
  // Store-radius proof: documentation photos and closing an open visit are
  // only allowed physically at the store (radius from the server rules).
  // ------------------------------------------------------------------
  Future<Position?> _currentPositionForProof() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return null;
      }
      final pos = await _waitForAccurateFix();
      if (pos != null) _lastKnownPosition = pos;
      return pos;
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] proof position failed: $e');
      return null;
    }
  }

  /// Streams GPS fixes until one reaches the target accuracy (or ~25 s pass,
  /// then the best fix seen is used). A dialog shows the live accuracy so the
  /// specialist waits at the door instead of being rejected on a weak reading.
  Future<Position?> _waitForAccurateFix() async {
    final target = _targetLocationAccuracyMeters;
    final accuracy = ValueNotifier<double?>(null);
    final done = Completer<Position?>();
    Position? best;
    bool cancelled = false;
    bool dialogShown = false;

    void finish(Position? p) {
      if (!done.isCompleted) done.complete(p);
    }

    final sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 0),
    ).listen((p) {
      if (best == null || p.accuracy < best!.accuracy) best = p;
      accuracy.value = p.accuracy;
      if (p.accuracy <= target) finish(p);
    }, onError: (e) => debugPrint('⚠️ [StoreVisitsController] position stream: $e'));
    final timeout = Timer(const Duration(seconds: 25), () => finish(best));

    // Only bother the user with the dialog when the first fix isn't good enough.
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (done.isCompleted) return;
      dialogShown = true;
      Get.dialog(
        LocationAccuracyWaitDialog(
          accuracy: accuracy,
          targetMeters: target,
          onCancel: () {
            cancelled = true;
            finish(null);
          },
        ),
        barrierDismissible: false,
      );
    });

    final result = await done.future;
    await sub.cancel();
    timeout.cancel();
    if (dialogShown && (Get.isDialogOpen ?? false)) Get.back();
    Future.delayed(const Duration(seconds: 1), accuracy.dispose);
    if (cancelled) return null;
    return result ?? best;
  }

  void _logGeofenceEvent(StoreVisitModel visit, String stage, String result, Position pos) {
    if (!Get.isRegistered<ApiClient>()) return;
    Get.find<ApiClient>().postData(
      '${AppConstants.marketerVisitsUri}/${visit.id}/geofence-events',
      {
        'stage': stage,
        'result': result,
        'latitude': pos.latitude.toString(),
        'longitude': pos.longitude.toString(),
        'accuracy': pos.accuracy.toStringAsFixed(0),
      },
      handleError: false,
    ).catchError((e) {
      debugPrint('⚠️ [StoreVisitsController] geofence event: $e');
      return Response(statusCode: 0);
    });
  }

  /// The specialist is at the store but the saved pin is wrong: send the
  /// current (accurate) position + a fresh storefront photo. The pin only
  /// moves after a supervisor approves it in the dashboard.
  Future<void> requestStoreLocationCorrection() async {
    final visit = _activeVisit;
    if (visit == null || _sendingLocationCorrection || _proofCheckRunning) return;
    final pos = await _currentPositionForProof();
    if (pos == null) {
      showCustomSnackBar('location_required_for_photo'.tr, isError: true, showDuration: 4);
      return;
    }
    if (pos.isMocked) {
      showCustomSnackBar('mock_location_detected'.tr, isError: true, showDuration: 4);
      return;
    }
    if (pos.accuracy > _maxLocationAccuracyMeters) {
      showCustomSnackBar(
        'location_accuracy_too_low'.trParams({'accuracy': pos.accuracy.round().toString()}),
        isError: true,
        showDuration: 5,
      );
      return;
    }
    XFile? photo;
    try {
      photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
        preferredCameraDevice: CameraDevice.rear,
      );
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] correction photo: $e');
    }
    if (photo == null) return;

    _sendingLocationCorrection = true;
    update();
    try {
      final res = await Get.find<ApiClient>().postMultipartData(
        '${AppConstants.marketerVisitsUri}/${visit.id}/location-correction',
        {
          'latitude': pos.latitude.toString(),
          'longitude': pos.longitude.toString(),
          'accuracy': pos.accuracy.toStringAsFixed(0),
          'is_mocked': pos.isMocked ? '1' : '0',
        },
        [MultipartBody('front_image', photo)],
        handleError: false,
      );
      final body = res.body;
      if (res.statusCode == 200) {
        _lastGeofenceRejectedMeters = null;
        showCustomSnackBar('location_correction_sent'.tr, isError: false, showDuration: 5);
      } else {
        final msg = body is Map ? body['message'] : null;
        showCustomSnackBar((msg ?? 'something_went_wrong'.tr).toString(), isError: true, showDuration: 5);
      }
    } catch (e) {
      showCustomSnackBar('something_went_wrong'.tr, isError: true);
    }
    _sendingLocationCorrection = false;
    update();
  }

  bool _isInsideRadius(StoreVisitModel visit, Position pos, {String stage = 'close'}) {
    final bool logHere = stage != 'close'; // the server logs close checks itself
    if (pos.isMocked) {
      showCustomSnackBar('mock_location_detected'.tr, isError: true, showDuration: 4);
      return false;
    }
    if (pos.accuracy > _maxLocationAccuracyMeters) {
      if (logHere) _logGeofenceEvent(visit, stage, 'weak_accuracy', pos);
      showCustomSnackBar(
        'location_accuracy_too_low'.trParams({'accuracy': pos.accuracy.round().toString()}),
        isError: true,
        showDuration: 5,
      );
      return false;
    }
    if (visit.latitude == null || visit.longitude == null) return true;
    final meters = Geolocator.distanceBetween(pos.latitude, pos.longitude, visit.latitude!, visit.longitude!).round();
    if (meters <= closeRadiusMeters) {
      _lastGeofenceRejectedMeters = null;
      return true;
    }
    // GPS-error tolerance: accepted when the error margin explains the gap and
    // the distance stays under the fixed cap; the visit is flagged for review.
    if ((meters - pos.accuracy) <= closeRadiusMeters && meters <= _locationHardCapMeters) {
      if (logHere) _logGeofenceEvent(visit, stage, 'tolerated', pos);
      _lastGeofenceRejectedMeters = null;
      return true;
    }
    if (logHere) _logGeofenceEvent(visit, stage, 'rejected', pos);
    _lastGeofenceRejectedMeters = meters;
    update();
    showCustomSnackBar(
      'outside_store_radius'.trParams({'distance': '$meters', 'radius': '$closeRadiusMeters'}),
      isError: true,
      showDuration: 5,
    );
    return false;
  }

  /// True when there is no open visit to check against, or the marketer is
  /// inside the open visit's store radius right now.
  Future<bool> ensureInsideStoreRadius({String stage = 'photo'}) async {
    final visit = _activeVisit;
    if (visit == null) return true;
    if (_proofCheckRunning) return false;
    _proofCheckRunning = true;
    try {
      final pos = await _currentPositionForProof();
      if (pos == null) {
        showCustomSnackBar('location_required_for_photo'.tr, isError: true, showDuration: 4);
        return false;
      }
      return _isInsideRadius(visit, pos, stage: stage);
    } finally {
      _proofCheckRunning = false;
    }
  }

  bool _proofCheckRunning = false;

  /// Fresh accurate GPS fix (waits with the accuracy dialog) — used to check
  /// the store pin against the specialist's real position before a visit starts.
  Future<Position?> accurateCurrentPosition() => _currentPositionForProof();

  // ------------------------------------------------------------------
  // Never stuck in an open visit (Ali, visit 549 «فيرد» 2026-12-06):
  // cancel with a reason, or alert the supervisor from inside the visit.
  // ------------------------------------------------------------------
  bool _visitActionBusy = false;
  bool get visitActionBusy => _visitActionBusy;

  Future<bool> cancelActiveVisit(String reason) async {
    final visit = _activeVisit;
    if (visit == null || _visitActionBusy) return false;
    if (reason.trim().length < 5) {
      showCustomSnackBar('cancel_visit_reason_required'.tr, isError: true);
      return false;
    }
    _visitActionBusy = true;
    update();
    try {
      final res = await Get.find<ApiClient>().postData(
        '${AppConstants.marketerVisitsUri}/${visit.id}/cancel',
        {'reason': reason.trim()},
        handleError: false,
      );
      final body = res.body;
      if (res.statusCode == 200) {
        _visitTimer?.cancel();
        _activeVisit = null;
        _elapsedVisitSeconds = 0;
        _lastGeofenceRejectedMeters = null;
        try {
          await VisitDraftStore.clear(visit.id);
        } catch (_) {}
        showCustomSnackBar('visit_cancelled_success'.tr, isError: false);
        await loadVisits();
        return true;
      }
      final msg = body is Map ? body['message'] : null;
      showCustomSnackBar((msg ?? 'something_went_wrong'.tr).toString(), isError: true);
    } catch (e) {
      showCustomSnackBar('something_went_wrong'.tr, isError: true);
    } finally {
      _visitActionBusy = false;
      update();
    }
    return false;
  }

  Future<void> contactSupervisorForVisit() async {
    final visit = _activeVisit;
    if (visit == null || _visitActionBusy) return;
    _visitActionBusy = true;
    update();
    String number = '';
    try {
      final res = await Get.find<ApiClient>().postData(
        '${AppConstants.marketerVisitsUri}/${visit.id}/help',
        {
          'message': _lastGeofenceRejectedMeters != null
              ? 'store_pin_far_help_message'.trParams({'distance': '$_lastGeofenceRejectedMeters'})
              : '',
        },
        handleError: false,
      );
      final body = res.body;
      if (res.statusCode == 200 && body is Map && body['data'] is Map) {
        number = '${body['data']['support_whatsapp'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
      }
      showCustomSnackBar('supervisor_notified'.tr, isError: false, showDuration: 4);
    } catch (e) {
      showCustomSnackBar('something_went_wrong'.tr, isError: true);
    } finally {
      _visitActionBusy = false;
      update();
    }
    if (number.isNotEmpty) {
      if (number.startsWith('0')) number = '966${number.substring(1)}';
      final text = Uri.encodeComponent('supervisor_whatsapp_text'.trParams({'store': visit.storeName, 'id': visit.id}));
      try {
        await launchUrl(Uri.parse('https://wa.me/$number?text=$text'), mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------------
  // Visit notes (what the manager/owner said) + "merchant refused to give
  // contact data" instead of typing junk like "رافض" into name/phone.
  // ------------------------------------------------------------------
  final TextEditingController visitNotesController = TextEditingController();
  bool _contactRefused = false;
  bool get contactRefused => _contactRefused;
  void setContactRefused(bool value) {
    _contactRefused = value;
    update();
    _scheduleVisitDraftSave();
  }

  // Anti-spoofing live camera capture (strictly camera, no gallery)
  Future<void> captureStorePhoto({required bool isFrontImage}) async {
    if (isFrontImage) {
      await captureFrontImage();
    } else {
      await captureInsideImage();
    }
  }

  Future<void> captureFrontImage() async {
    registerActivity();
    if (!await ensureInsideStoreRadius(stage: 'photo_front')) return;
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (photo != null) {
        _frontImagePath = photo.path;
        _frontPhotoCapturedTime = DateTime.now();
        update(); _scheduleVisitDraftSave();
      }
    } catch (e) {
      debugPrint('Front photo capture camera error: $e. Falling back to gallery...');
      try {
        final XFile? photo = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
        );
        if (photo != null) {
          _frontImagePath = photo.path;
          _frontPhotoCapturedTime = DateTime.now();
          update(); _scheduleVisitDraftSave();
        }
      } catch (e2) {
        debugPrint('Gallery fallback error: $e2');
      }
    }
  }

  Future<void> captureInsideImage() async {
    registerActivity();
    if (!await ensureInsideStoreRadius(stage: 'photo_inside')) return;
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (photo != null) {
        _insideImagePath = photo.path;
        _insidePhotoCapturedTime = DateTime.now();
        update(); _scheduleVisitDraftSave();
      }
    } catch (e) {
      debugPrint('Inside photo capture camera error: $e. Falling back to gallery...');
      try {
        final XFile? photo = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 70,
        maxWidth: 1600,
        maxHeight: 1600,
        );
        if (photo != null) {
          _insideImagePath = photo.path;
          _insidePhotoCapturedTime = DateTime.now();
          update(); _scheduleVisitDraftSave();
        }
      } catch (e2) {
        debugPrint('Gallery fallback error: $e2');
      }
    }
  }

  void toggleConfidentialReport() {
    _isConfidentialReportExpanded = !_isConfidentialReportExpanded;
    update();
  }

  // Save digital signature
  void setContractSignature(String path) {
    applyContractSignature(path);
  }

  void applyContractSignature(String path) {
    if (_activeVisit != null) {
      _activeVisit = _activeVisit!.copyWith(
        contractSignaturePath: path,
        pipelineStep: StorePipelineStep.contractSigned,
      );
      _selectedPipelineStep = StorePipelineStep.contractSigned;
      update();
    }
  }

  // Finish visit logic with qualification evaluation & backend API sync
  Future<bool> submitAndFinishVisit({
    StoreVisitModel? targetVisit,
    bool isNafathVerified = false,
    String? nafathNationalId,
    String? nafathRequestId,
  }) async {
    final baseVisit = targetVisit ?? _activeVisit;
    if (baseVisit == null) return false;

    // An open visit can only be closed from inside the store radius; the
    // server enforces the same rule (VISIT_OUTSIDE_STORE_RADIUS).
    Position? closePosition;
    if (baseVisit.visitStatus == StoreVisitStatus.inProgress) {
      closePosition = await _currentPositionForProof();
      if (closePosition == null) {
        if (closeRequiresLocation) {
          showCustomSnackBar('location_required_to_close_visit'.tr, isError: true, showDuration: 4);
          return false;
        }
      } else if (!_isInsideRadius(baseVisit, closePosition)) {
        return false;
      }
    }

    final bool isContractStep = (_selectedPipelineStep == StorePipelineStep.contractSigned ||
        baseVisit.pipelineStep == StorePipelineStep.contractSigned);

    // A contract visit is ONLY officially completed when Nafath verification is confirmed successful!
    final bool isContractOfficiallyCompleted = isContractStep && isNafathVerified;

    final bool isDisqualifiedOrRejected = (_selectedPipelineStep == StorePipelineStep.rejected ||
        _selectedPipelineStep == StorePipelineStep.notQualified);

    final bool isFollowUpNeeded = !isContractOfficiallyCompleted &&
        !isDisqualifiedOrRejected &&
        (_selectedPipelineStep == StorePipelineStep.gracePeriod ||
            _selectedPipelineStep == StorePipelineStep.negotiating ||
            _selectedPipelineStep == StorePipelineStep.interested ||
            _selectedFollowUpDate != null);

    // Outcome logic: qualified if contract signed and nafath verified, or minimum conditions met
    final bool isQualified = isContractOfficiallyCompleted ||
        (!isContractStep &&
            (_selectedPipelineStep != StorePipelineStep.notMet &&
                _selectedPipelineStep != StorePipelineStep.rejected &&
                _selectedPipelineStep != StorePipelineStep.notQualified) &&
            (_frontImagePath != null || _insideImagePath != null || baseVisit.frontImagePath != null));

    // Status: if it's a contract step but Nafath is NOT yet verified, it MUST stay inProgress (pending verification)!
    final StoreVisitStatus finalVisitStatus = isFollowUpNeeded
        ? StoreVisitStatus.followUp
        : (isContractStep && !isNafathVerified
            ? StoreVisitStatus.inProgress
            : StoreVisitStatus.completed);

    String? effectiveClosingReason = _selectedClosingReason ?? baseVisit.closingReason;
    String effectiveOtherDetails = otherReasonController.text.trim().isNotEmpty
        ? otherReasonController.text.trim()
        : (baseVisit.closingReasonOtherDetails ?? '');
    if (_selectedPipelineStep == StorePipelineStep.notMet) {
      effectiveClosingReason = 'لم تتم المقابلة';
      effectiveOtherDetails = reasonNotMetController.text.trim();
    } else if (_selectedPipelineStep == StorePipelineStep.rejected) {
      effectiveClosingReason = 'رفض';
      effectiveOtherDetails = reasonRejectedController.text.trim();
    } else if (_selectedPipelineStep == StorePipelineStep.notQualified) {
      effectiveClosingReason = 'غير مؤهل';
      effectiveOtherDetails = reasonDisqualifiedController.text.trim();
    }

    String fullConfidentialNotes = confidentialNotesController.text.trim();
    if (confidentialTitleController.text.trim().isNotEmpty) {
      fullConfidentialNotes = '[${confidentialTitleController.text.trim()}] $fullConfidentialNotes';
    }
    if (fullConfidentialNotes.isEmpty && baseVisit.confidentialNotes != null) {
      fullConfidentialNotes = baseVisit.confidentialNotes!;
    }

    final effectiveStoreName = storeNameController.text.trim().isNotEmpty
        ? storeNameController.text.trim()
        : baseVisit.storeName;
    final effectiveManagerName = managerNameController.text.trim().isNotEmpty
        ? managerNameController.text.trim()
        : baseVisit.managerName;
    final effectivePhone = phoneController.text.trim().isNotEmpty
        ? phoneController.text.trim()
        : baseVisit.phone;
    final effectiveOpenings = int.tryParse(openingsController.text.trim()) ?? baseVisit.openingsCount;
    final effectiveCrNumber = crNumberController.text.trim().isNotEmpty
        ? crNumberController.text.trim()
        : baseVisit.crNumber;

    final updated = baseVisit.copyWith(
      storeName: effectiveStoreName,
      managerName: effectiveManagerName,
      phone: effectivePhone,
      openingsCount: effectiveOpenings,
      crNumber: effectiveCrNumber,
      visitNotes: visitNotesController.text.trim(),
      contactRefused: _contactRefused,
      decisionMakerName: decisionMakerNameController.text.trim().isNotEmpty ? decisionMakerNameController.text.trim() : baseVisit.decisionMakerName,
      decisionMakerPhone: decisionMakerPhoneController.text.trim().isNotEmpty ? decisionMakerPhoneController.text.trim() : baseVisit.decisionMakerPhone,
      decisionMakerBestTime: _selectedDecisionMakerBestTime ?? baseVisit.decisionMakerBestTime,
      interviewedPersonRole: _selectedInterviewedPersonRole ?? baseVisit.interviewedPersonRole,
      pipelineStep: _selectedPipelineStep != StorePipelineStep.notMet ? _selectedPipelineStep : baseVisit.pipelineStep,
      visitStatus: finalVisitStatus,
      isQualifiedOutcome: isQualified,
      frontImagePath: _frontImagePath ?? baseVisit.frontImagePath,
      insideImagePath: _insideImagePath ?? baseVisit.insideImagePath,
      nextFollowUpDate: isFollowUpNeeded
          ? (_selectedFollowUpDate ?? baseVisit.nextFollowUpDate)
          : null,
      nextFollowUpCommitments: isFollowUpNeeded
          ? (commitmentsController.text.trim().isNotEmpty
              ? commitmentsController.text.trim()
              : baseVisit.nextFollowUpCommitments)
          : null,
      obstaclesNotes: obstaclesController.text.trim().isNotEmpty
          ? obstaclesController.text.trim()
          : baseVisit.obstaclesNotes,
      closingReason: effectiveClosingReason,
      closingReasonOtherDetails: effectiveOtherDetails,
      confidentialNotes: fullConfidentialNotes,
      durationMinutes: _elapsedVisitSeconds > 0 ? (_elapsedVisitSeconds / 60).ceil() : baseVisit.durationMinutes,
      completedAt: DateTime.now(),
    );

    // Update in all visits list immediately
    final index = _allVisits.indexWhere((v) => v.id == updated.id);
    if (index != -1) {
      _allVisits[index] = updated;
    } else {
      _allVisits.add(updated);
    }

    final finishedVisitId = updated.id;
    _visitTimer?.cancel();
    _activeVisit = null;
    update();

    // Call backend API and await
    try {
      if (Get.isRegistered<ApiClient>()) {
        // Multipart: _frontImagePath/_insideImagePath are also used by the UI
        // to show an "already captured" thumbnail, so they get populated
        // from the server's *relative storage path* (e.g. "marketer/visits/x.jpg")
        // whenever a visit is created/resumed/started -- not just on a fresh
        // local capture via captureFrontImage()/captureInsideImage(). Only a
        // path that actually exists on this device is a real local file safe
        // to wrap in XFile() and re-upload; a server path isn't, and wrapping
        // it throws (readAsBytes() on a nonexistent file), which used to be
        // silently swallowed and still reported as success to the caller.
        final List<MultipartBody> multipart = [
          if (_frontImagePath != null && _frontImagePath!.isNotEmpty && File(_frontImagePath!).existsSync())
            MultipartBody('front_image', XFile(_frontImagePath!)),
          if (_insideImagePath != null && _insideImagePath!.isNotEmpty && File(_insideImagePath!).existsSync())
            MultipartBody('inside_image', XFile(_insideImagePath!)),
        ];

        final res = await Get.find<ApiClient>().postMultipartData(
          '${AppConstants.marketerVisitsUri}/$finishedVisitId/complete',
          {
            'store_name': updated.storeName,
            'manager_name': updated.managerName,
            'phone': updated.phone,
            'openings_count': updated.openingsCount.toString(),
            'cr_number': updated.crNumber,
            'cr_refused': updated.crRefused ? '1' : '0',
            'cr_refused_reason': updated.crRefused ? (updated.crRefusedReason ?? '') : '',
            'decision_maker_name': updated.decisionMakerName ?? '',
            'decision_maker_phone': updated.decisionMakerPhone ?? '',
            'decision_maker_best_time': updated.decisionMakerBestTime ?? '',
            'interviewed_person_role': updated.interviewedPersonRole ?? '',
            'pipeline_step': updated.pipelineStep.apiValue,
            'interest_status': _selectedInterestStatus,
            'selected_promo': updated.selectedPromo ?? '',
            'visit_status': updated.visitStatus == StoreVisitStatus.followUp
                ? 'follow_up'
                : (updated.visitStatus == StoreVisitStatus.inProgress ? 'in_progress' : 'completed'),
            'obstacles_notes': updated.obstaclesNotes ?? '',
            'closing_reason': updated.closingReason ?? '',
            'closing_reason_other_details': updated.closingReasonOtherDetails ?? '',
            'confidential_notes': updated.confidentialNotes ?? '',
            // PHP's (bool) cast treats any non-empty string (including "false")
            // as true, so booleans must travel as "1"/"0" over multipart, not
            // "true"/"false" -- that only holds for real JSON requests.
            'is_qualified': updated.isQualifiedOutcome ? '1' : '0',
            if (closePosition != null) 'latitude': closePosition.latitude.toString(),
            if (closePosition != null) 'longitude': closePosition.longitude.toString(),
            if (closePosition != null) 'location_accuracy': closePosition.accuracy.toStringAsFixed(0),
            'visit_notes': visitNotesController.text.trim(),
            'contact_refused': _contactRefused ? '1' : '0',
            'is_extended': updated.isExtended ? '1' : '0',
            'extended_minutes': updated.extendedMinutes.toString(),
            if (isFollowUpNeeded && updated.nextFollowUpDate != null)
              'next_follow_up_date': updated.nextFollowUpDate!.toIso8601String(),
            if (isFollowUpNeeded)
              'next_follow_up_commitments': updated.nextFollowUpCommitments ?? '',
            // Proof of the merchant's Nafath approval -- the backend refuses to
            // mark a contract as signed without a matching approved request.
            if (nafathNationalId != null && nafathNationalId.isNotEmpty)
              'nafath_national_id': nafathNationalId,
            if (nafathRequestId != null && nafathRequestId.isNotEmpty)
              'nafath_request_id': nafathRequestId,
          },
          multipart,
        );

        if (res.statusCode == 200) {
          VisitDraftStore.clear(finishedVisitId);
          showCustomSnackBar(
            'تم توثيق وإنهاء الزيارة بنجاح ومزامنتها مع الإدارة',
            isError: false,
            showDuration: 2,
          );
        } else {
          final errorMsg = res.body?['message'] ?? 'حدث خطأ أثناء توثيق الزيارة في الخادم';
          showCustomSnackBar(errorMsg.toString(), isError: true, showDuration: 4);
          return false;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] completeVisit api error: $e');
      showCustomSnackBar('server_connection_failed_saved_locally'.tr, isError: true);
      return false;
    }

    // Update main shift metrics only if visit is truly completed
    if (finalVisitStatus == StoreVisitStatus.completed && Get.isRegistered<EmployeeShiftController>()) {
      Get.find<EmployeeShiftController>().recordVisitCompleted(isQualified);
    }

    return true;
  }

  /// Fetch pre-visit details including supervisor recommendations & previous visit outcome
  Future<Map<String, dynamic>?> fetchVisitDetails(String visitId) async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(
          '${AppConstants.marketerVisitsUri}/$visitId/details',
        );
        if (res.statusCode == 200 && res.body != null && res.body['data'] is Map) {
          return Map<String, dynamic>.from(res.body['data']);
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] fetchVisitDetails error: $e');
    }
    return null;
  }

  /// Fetch real AI visit intelligence analysis from backend before final submission
  Future<Map<String, dynamic>?> analyzeVisitSummary(StoreVisitModel visit) async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().postData(
          '${AppConstants.marketerVisitsUri}/${visit.id}/analyze',
          {
            'pipeline_step': visit.pipelineStep.name,
            'interest_status': visit.interestStatus ?? _selectedInterestStatus,
            'obstacles_notes': visit.obstaclesNotes ?? obstaclesController.text.trim(),
            'next_follow_up_commitments': visit.nextFollowUpCommitments ?? commitmentsController.text.trim(),
            'selected_promo': visit.selectedPromo ?? '',
            'closing_reason': visit.closingReason ?? _selectedClosingReason ?? '',
            'duration_minutes': _elapsedVisitSeconds > 0 ? (_elapsedVisitSeconds / 60).ceil() : visit.durationMinutes,
            'decision_maker_phone': visit.decisionMakerPhone ?? decisionMakerPhoneController.text.trim(),
            'phone': visit.phone,
          },
        );
        if (res.statusCode == 200 && res.body != null && res.body['data'] is Map) {
          return Map<String, dynamic>.from(res.body['data']);
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] analyzeVisitSummary error: $e');
    }
    return null;
  }

  // =========================================================================
  // Contract Activation State & Methods (R01)
  // =========================================================================
  ContractActivationModel? currentActivation;
  bool isActivationLoading = false;
  List<ContractActivationModel> inActivationContracts = [];

  Future<void> loadContractActivation(int storeId, {String? contractNumber}) async {
    isActivationLoading = true;
    update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final query = contractNumber != null ? '?contract_number=$contractNumber' : '';
        final res = await Get.find<ApiClient>().getData('${AppConstants.contractActivationUri}/$storeId/activation$query');
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          currentActivation = ContractActivationModel.fromJson(Map<String, dynamic>.from(res.body['data']));
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadContractActivation error: $e');
    } finally {
      isActivationLoading = false;
      update();
    }
  }

  Future<bool> updateContractActivationItem(int storeId, String key, String status, {dynamic value, XFile? photoFile}) async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        Response res;
        if (photoFile != null) {
          List<MultipartBody> multipart = [
            MultipartBody('photo', photoFile),
          ];
          res = await Get.find<ApiClient>().postMultipartData(
            '${AppConstants.contractActivationUri}/$storeId/activation/item',
            {'key': key, 'status': status, if (value != null) 'value': value.toString()},
            multipart,
          );
        } else {
          res = await Get.find<ApiClient>().postData(
            '${AppConstants.contractActivationUri}/$storeId/activation/item',
            {'key': key, 'status': status, if (value != null) 'value': value},
          );
        }

        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          currentActivation = ContractActivationModel.fromJson(Map<String, dynamic>.from(res.body['data']));
          update();
          showCustomSnackBar('checklist_item_updated_success'.tr, isError: false);
          return true;
        } else {
          final msg = res.body?['message'] ?? 'checklist_item_updated_failed'.tr;
          showCustomSnackBar(msg.toString(), isError: true);
          return false;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] updateContractActivationItem error: $e');
      showCustomSnackBar('server_connection_failed'.tr, isError: true);
    }
    return false;
  }

  Future<bool> reportContractActivationIssue(int storeId, String notes) async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().postData(
          '${AppConstants.contractActivationUri}/$storeId/activation/report-issue',
          {'notes': notes},
        );
        if (res.statusCode == 200) {
          showCustomSnackBar('issue_reported_success'.tr, isError: false);
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] reportContractActivationIssue error: $e');
    }
    return false;
  }

  bool isInActivationListLoading = false;

  Future<void> loadInActivationContracts() async {
    isInActivationListLoading = true;
    update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData('${AppConstants.contractActivationUri}/in-activation');
        if (res.statusCode == 200 && res.body != null && res.body['data'] is List) {
          inActivationContracts = (res.body['data'] as List)
              .map((i) => ContractActivationModel.fromJson(Map<String, dynamic>.from(i)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadInActivationContracts error: $e');
    } finally {
      isInActivationListLoading = false;
      update();
    }
  }

  // Dynamic Commercial Contract Legal Clauses
  List<Map<String, dynamic>> dynamicContractClauses = [];
  bool isLoadingContractClauses = false;


  // [R03] Store Contacts Registry & WhatsApp Consent
  List<StoreContactModel> storeContacts = [];
  bool isLoadingContacts = false;

  /// Loads the contacts for this visit: by the real store when the visit is
  /// tied to one, otherwise by the visit itself (field-discovered stores have
  /// no stores row yet). Always clears the previous visit's contacts first so
  /// they never leak into another store's summary.
  Future<void> loadContactsForVisit(StoreVisitModel visit) async {
    storeContacts = [];
    update();
    final int storeId = (visit.storeId != null && visit.storeId! > 0) ? visit.storeId! : 0;
    final int? visitId = int.tryParse(visit.id);
    if (storeId == 0 && visitId == null) return;
    try {
      isLoadingContacts = true;
      update();
      if (Get.isRegistered<ApiClient>()) {
        final query = visitId != null ? '?marketer_visit_id=$visitId' : '';
        final res = await Get.find<ApiClient>().getData('/api/v1/customer/marketer/stores/$storeId/contacts$query');
        if (res.statusCode == 200 && res.body != null && res.body['data'] is List) {
          storeContacts = (res.body['data'] as List)
              .map((c) => StoreContactModel.fromJson(Map<String, dynamic>.from(c)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadContactsForVisit error: $e');
    } finally {
      isLoadingContacts = false;
      update();
    }
  }

  Future<void> loadStoreContacts(int storeId) async {
    try {
      isLoadingContacts = true;
      update();
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData('/api/v1/customer/marketer/stores/$storeId/contacts');
        if (res.statusCode == 200 && res.body != null && res.body['data'] is List) {
          storeContacts = (res.body['data'] as List)
              .map((c) => StoreContactModel.fromJson(Map<String, dynamic>.from(c)))
              .toList();
          update();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadStoreContacts error: $e');
    } finally {
      isLoadingContacts = false;
      update();
    }
  }

  Future<bool> addStoreContact({
    required int storeId,
    required String name,
    required String role,
    required String phone,
    String? nationality,
    String preferredLanguage = 'ar',
    bool whatsappConsent = true,
    int? marketerVisitId,
    String? notes,
  }) async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        final body = {
          'name': name,
          'role': role,
          'phone': phone,
          if (nationality != null) 'nationality': nationality,
          'preferred_language': preferredLanguage,
          'whatsapp_consent': whatsappConsent,
          if (marketerVisitId != null) 'marketer_visit_id': marketerVisitId,
          if (notes != null) 'notes': notes,
        };
        final res = await Get.find<ApiClient>().postData('/api/v1/customer/marketer/stores/$storeId/contacts', body);
        if (res.statusCode != 200 && res.statusCode != 201) {
          // The contact was NOT saved on the server -- say so instead of
          // pretending it was (that silently lost marketers' contacts before).
          final msg = res.body is Map ? res.body['message']?.toString() : null;
          showCustomSnackBar(msg ?? 'contact_save_failed'.tr, isError: true, showDuration: 4);
          return false;
        }
        if (res.statusCode == 200 || res.statusCode == 201) {
          if (res.body != null && res.body['data'] != null) {
            final newContact = StoreContactModel.fromJson(Map<String, dynamic>.from(res.body['data']));
            storeContacts.insert(0, newContact);
          } else {
            // Local fallback
            storeContacts.insert(0, StoreContactModel(
              storeId: storeId,
              name: name,
              role: role,
              phone: phone,
              nationality: nationality,
              preferredLanguage: preferredLanguage,
              whatsappConsent: whatsappConsent,
              consentAt: whatsappConsent ? DateTime.now() : null,
              notes: notes,
            ));
          }
          update();
          showCustomSnackBar('contact_added_success'.tr, isError: false);
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] addStoreContact error: $e');
      showCustomSnackBar('contact_save_failed'.tr, isError: true, showDuration: 4);
      return false;
    }
    // Only reached when no ApiClient is registered (should not happen in the
    // real app) -- keep the local entry so the form isn't lost.
    storeContacts.insert(0, StoreContactModel(
      storeId: storeId,
      name: name,
      role: role,
      phone: phone,
      nationality: nationality,
      preferredLanguage: preferredLanguage,
      whatsappConsent: whatsappConsent,
      consentAt: whatsappConsent ? DateTime.now() : null,
      notes: notes,
    ));
    update();
    showCustomSnackBar('contact_added_success'.tr, isError: false);
    return true;
  }

  Future<bool> deleteStoreContact(int contactId) async {
    try {
      storeContacts.removeWhere((c) => c.id == contactId);
      update();
      if (Get.isRegistered<ApiClient>()) {
        await Get.find<ApiClient>().deleteData('/api/v1/customer/marketer/contacts/$contactId');
      }
      showCustomSnackBar('contact_deleted_success'.tr, isError: false);
      return true;
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] deleteStoreContact error: $e');
    }
    return false;
  }

  /// Turns a store contact into a supervised marketer under the current
  /// growth specialist -- auto-approved, no admin review.
  // Official store links (customer/partner app and the captain/driver app).
  static const String _customerAppAndroid = 'https://play.google.com/store/apps/details?id=com.food.shala';
  static const String _customerAppIos = 'https://apps.apple.com/sa/app/id6739772273';
  static const String _driverAppAndroid = 'https://play.google.com/store/apps/details?id=com.delivery.shala';
  static const String _driverAppIos = 'https://apps.apple.com/sa/app/id6739773753';

  /// This specialist's own referral code (used to attribute drivers).
  String? get myReferralCode {
    try {
      if (Get.isRegistered<ProfileController>()) {
        final c = Get.find<ProfileController>().userInfoModel?.refCode;
        if (c != null && c.trim().isNotEmpty) return c.trim();
      }
    } catch (_) {}
    return null;
  }

  static const String _merchantAppAndroid = 'https://play.google.com/store/apps/details?id=com.captain.shala';
  static const String _shellaWebsite = 'https://shellafood.com';
  // Official marketer-app page (APK until the Play listing is live, then it
  // redirects there) -- the Play id com.food.shala.marketer is not published.
  static const String _marketerAppPage = 'https://shellafood.com/marketer-app';
  static const String _waPackage = 'com.whatsapp';
  static const String _waBusinessPackage = 'com.whatsapp.w4b';

  /// The signed-in specialist's display name (used to sign invitations).
  String get specialistName {
    try {
      if (Get.isRegistered<ProfileController>()) {
        final u = Get.find<ProfileController>().userInfoModel;
        final n = '${u?.fName ?? ''} ${u?.lName ?? ''}'.trim();
        if (n.isNotEmpty) return n;
      }
    } catch (_) {}
    return 'shella_team_name'.tr;
  }

  /// Which invitation a store role receives: owner (merchant app),
  /// staff (Shella app + referral), driver (Captain app) or marketer.
  static String inviteKindForRole(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
      case 'partner':
      case 'manager':
      case 'branch_manager':
        return 'owner';
      case 'driver':
        return 'driver';
      // Cashiers and workers earn per customer they register (Ali's growth
      // network rules) -> they get the marketer app + their own code, not the
      // customer app (field report, Mohammed 2026-12-02).
      case 'marketer':
      case 'cashier':
      case 'worker':
        return 'marketer';
      default:
        return 'staff';
    }
  }

  /// Translates [key] in the contact's own language (not the app's), falling
  /// back to English for languages the app doesn't ship, then Arabic.
  String _trIn(String key, String lang, Map<String, String> params) {
    final t = Get.translations;
    String out = t[lang]?[key] ?? t['en']?[key] ?? t['ar']?[key] ?? key.tr;
    params.forEach((k, v) => out = out.replaceAll('@$k', v));
    return out;
  }

  /// Builds the role-specific invitation in the contact's preferred language.
  String buildInviteMessage(StoreContactModel contact, {String? code, String? storeName}) {
    final kind = inviteKindForRole(contact.role);
    final params = <String, String>{
      'name': contact.name,
      'store': (storeName ?? contact.visitStoreName ?? '').trim().isEmpty ? '-' : (storeName ?? contact.visitStoreName)!.trim(),
      'specialist': specialistName,
      'site': _shellaWebsite,
      'phone': contact.phone,
      'code': (code ?? myReferralCode ?? '-'),
    };
    switch (kind) {
      case 'owner':
        return _trIn('invite_owner_whatsapp_msg', contact.preferredLanguage, {...params, 'android': _merchantAppAndroid});
      case 'driver':
        return _trIn('invite_driver_whatsapp_msg', contact.preferredLanguage,
            {...params, 'android': _driverAppAndroid, 'ios': _driverAppIos});
      case 'marketer':
        return _trIn('invite_marketer_whatsapp_msg', contact.preferredLanguage,
            {...params, 'android': _marketerAppPage, 'ios': _marketerAppPage});
      default:
        return _trIn('invite_staff_whatsapp_msg', contact.preferredLanguage,
            {...params, 'android': _customerAppAndroid, 'ios': _customerAppIos});
    }
  }

  static String _waPhone(String raw) {
    var phone = raw.replaceAll(RegExp(r'\D'), '');
    if (phone.startsWith('00')) phone = phone.substring(2);
    if (phone.startsWith('05')) {
      phone = '966${phone.substring(1)}';
    } else if (phone.startsWith('5')) {
      phone = '966$phone';
    }
    return phone;
  }

  /// Asks which WhatsApp to use when both are installed (a specialist whose
  /// number lives on WhatsApp Business got "your number isn't registered"
  /// because links always opened the personal WhatsApp).
  Future<String?> _pickWhatsAppPackage() {
    final isDark = Get.isDarkMode;
    final bg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final text = isDark ? Colors.white : const Color(0xFF111827);
    Widget option(String pkg, String label, IconData icon) => ListTile(
          leading: Icon(icon, color: const Color(0xFF25D366)),
          title: Text(label, style: TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700, color: text)),
          onTap: () => Get.back(result: pkg),
        );
    return Get.bottomSheet<String>(
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('choose_whatsapp_app'.tr,
                style: TextStyle(fontFamily: 'Tajawal', fontSize: 15, fontWeight: FontWeight.w800, color: text)),
            const SizedBox(height: 8),
            option(_waBusinessPackage, 'whatsapp_business_app'.tr, Icons.storefront_outlined),
            option(_waPackage, 'whatsapp_personal_app'.tr, Icons.chat_bubble_outline),
          ]),
        ),
      ),
      backgroundColor: bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    );
  }

  /// Opens a WhatsApp chat with [text] pre-filled. Returns the channel used
  /// ('whatsapp' / 'whatsapp_business') or null when nothing could open it.
  Future<String?> openWhatsAppChat(String rawPhone, String text) async {
    final url = 'https://wa.me/${_waPhone(rawPhone)}?text=${Uri.encodeComponent(text)}';
    if (GetPlatform.isAndroid) {
      try {
        final installed = <String>[];
        for (final pkg in [_waBusinessPackage, _waPackage]) {
          final ok = await AndroidIntent(action: 'action_view', data: url, package: pkg).canResolveActivity();
          if (ok == true) installed.add(pkg);
        }
        String? pkg;
        if (installed.length == 1) {
          pkg = installed.first;
        } else if (installed.length > 1) {
          pkg = await _pickWhatsAppPackage();
          if (pkg == null) return null; // dismissed
        }
        if (pkg != null) {
          await AndroidIntent(action: 'action_view', data: url, package: pkg).launch();
          return pkg == _waBusinessPackage ? 'whatsapp_business' : 'whatsapp';
        }
      } catch (e) {
        debugPrint('⚠️ [StoreVisitsController] WhatsApp intent failed, falling back: $e');
      }
    }
    try {
      if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return 'whatsapp';
    } catch (_) {}
    showCustomSnackBar('whatsapp_open_failed'.tr, isError: true);
    return null;
  }

  /// Records the invitation on the server and refreshes the contact everywhere.
  Future<void> _logInvite(StoreContactModel contact, String channel) async {
    StoreContactModel updated = contact.copyWith(
      inviteCount: contact.inviteCount + 1,
      lastInvitedAt: DateTime.now(),
      onboardingStatus: contact.isRegistered ? contact.onboardingStatus : 'invited',
    );
    if (contact.id != null && Get.isRegistered<ApiClient>()) {
      try {
        final res = await Get.find<ApiClient>()
            .postData('/api/v1/customer/marketer/contacts/${contact.id}/invited', {'channel': channel});
        if (res.statusCode == 200 && res.body is Map && res.body['data'] is Map) {
          updated = StoreContactModel.fromJson(Map<String, dynamic>.from(res.body['data']));
        }
      } catch (e) {
        debugPrint('❌ [StoreVisitsController] logInvite error: $e');
      }
    }
    _replaceContact(updated);
  }

  void _replaceContact(StoreContactModel c) {
    final i = storeContacts.indexWhere((x) => x.id != null && x.id == c.id);
    if (i >= 0) storeContacts[i] = c;
    final j = myContacts.indexWhere((x) => x.id != null && x.id == c.id);
    if (j >= 0) {
      myContacts[j] = StoreContactModel.fromJson({
        ...c.toJson(),
        'invite_count': c.inviteCount,
        'last_invited_at': c.lastInvitedAt?.toIso8601String(),
        'onboarding_status': c.onboardingStatus,
        'registered_as': c.registeredAs,
        'visit_store_name': myContacts[j].visitStoreName,
      });
    }
    update();
  }

  /// One entry point for every role: builds that role's message in the
  /// contact's language, opens WhatsApp and records the invitation.
  /// Marketers are converted first (creates their account + code).
  Future<void> sendRoleInvite(StoreContactModel contact, {String? storeName, String? code}) async {
    if (inviteKindForRole(contact.role) == 'marketer' && code == null) {
      await convertContactToMarketer(contact, storeName: storeName);
      return;
    }
    final message = buildInviteMessage(contact, code: code, storeName: storeName);
    final channel = await openWhatsAppChat(contact.phone, message);
    if (channel != null) await _logInvite(contact, channel);
  }

  /// Kept for older call sites.
  Future<void> sendWhatsAppInvite(StoreContactModel contact, {required bool driver, String? code}) async {
    await sendRoleInvite(driver ? contact.copyWith(role: 'driver') : contact.copyWith(role: 'marketer'),
        code: driver ? null : (code ?? '-'));
  }

  final Set<String> _convertingPhones = {};

  Future<bool> convertContactToMarketer(StoreContactModel contact, {String? storeName}) async {
    if (!Get.isRegistered<ApiClient>()) return false;
    if (!_convertingPhones.add(contact.phone)) return false;
    try {
      return await _convertContactToMarketerOnce(contact, storeName: storeName);
    } finally {
      _convertingPhones.remove(contact.phone);
    }
  }

  Future<bool> _convertContactToMarketerOnce(StoreContactModel contact, {String? storeName}) async {
    try {
      final res = await Get.find<ApiClient>().postData('/api/v1/customer/marketer/network/convert-contact', {
        'name': contact.name,
        'phone': contact.phone,
        'role': contact.role,
        'preferred_language': contact.preferredLanguage,
      });
      final body = res.body is Map ? res.body as Map : const {};
      final data = body['data'];
      final code = data is Map ? data['ref_code']?.toString() : null;
      final asMarketer = contact.copyWith(role: 'marketer');
      if (res.statusCode == 200 || res.statusCode == 201) {
        showCustomSnackBar('convert_to_marketer_success'.tr, isError: false);
        // Tell the new marketer how to sign in and what their code is --
        // converting alone created the account but never informed them.
        final channel = await openWhatsAppChat(contact.phone,
            buildInviteMessage(asMarketer, code: code ?? '-', storeName: storeName));
        if (channel != null) await _logInvite(contact, channel);
        return true;
      }
      if (res.statusCode == 409 && body['code'] == 'ALREADY_MARKETER' && code != null && code.isNotEmpty) {
        // Already a marketer: re-send the invitation with their existing code.
        showCustomSnackBar('already_marketer_resend'.tr, isError: false);
        final channel = await openWhatsAppChat(contact.phone,
            buildInviteMessage(asMarketer, code: code, storeName: storeName));
        if (channel != null) await _logInvite(contact, channel);
        return true;
      }
      final msg = body['message'] ?? 'convert_to_marketer_failed'.tr;
      showCustomSnackBar(msg.toString(), isError: true);
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] convertContactToMarketer error: $e');
      showCustomSnackBar('convert_to_marketer_failed'.tr, isError: true);
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // "My contacts" follow-up list: every person this specialist added, with
  // onboarding status (new / invited / registered / active).
  // ---------------------------------------------------------------------------
  List<StoreContactModel> myContacts = [];
  Map<String, int> myContactsCounts = {};
  bool isLoadingMyContacts = false;

  Future<void> loadMyContacts() async {
    if (!Get.isRegistered<ApiClient>()) return;
    isLoadingMyContacts = true;
    update();
    try {
      final res = await Get.find<ApiClient>().getData('/api/v1/customer/marketer/contacts');
      if (res.statusCode == 200 && res.body is Map && res.body['data'] is List) {
        myContacts = (res.body['data'] as List)
            .map((c) => StoreContactModel.fromJson(Map<String, dynamic>.from(c)))
            .toList();
        final counts = res.body['counts'];
        myContactsCounts = counts is Map
            ? counts.map((k, v) => MapEntry(k.toString(), int.tryParse(v.toString()) ?? 0))
            : {};
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadMyContacts error: $e');
    } finally {
      isLoadingMyContacts = false;
      update();
    }
  }

  Future<void> loadContractTemplateClauses() async {
    try {
      isLoadingContractClauses = true;
      update();
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData('${AppConstants.contractActivationUri}/template-clauses');
        if (res.statusCode == 200 && res.body != null && res.body['data'] is List) {
          dynamicContractClauses = (res.body['data'] as List)
              .map((e) => Map<String, dynamic>.from(e))
              .where((c) => c['is_active'] != false)
              .toList();
          update();
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadContractTemplateClauses error: $e');
    } finally {
      isLoadingContractClauses = false;
      update();
    }
  }
}
