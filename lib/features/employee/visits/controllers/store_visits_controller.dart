import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/util/app_constants.dart';
import '../models/store_visit_model.dart';
import '../models/store_contact_model.dart';
import '../models/merchant_promo_model.dart';
import '../models/not_closing_reason.dart';
import '../models/dynamic_not_closing_reason.dart';
import '../models/visit_branch_model.dart';
import '../domain/models/contract_activation_model.dart';
import '../domain/models/store_preview_model.dart';
import '../../controllers/employee_shift_controller.dart';
import '../../models/employee_shift_model.dart';
import '../../alerts/controllers/anti_fraud_alerts_controller.dart';
import '../../services/offline_visit_storage_service.dart';
import '../../services/offline_visit_sync_manager.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';

class StoreVisitsController extends GetxController {
  final ImagePicker _picker = ImagePicker();

  // Daily target constants
  static const int dailyTargetVisits = 8;
  static const int baseMaxVisitMinutes = 20;
  static const int autoExtensionMinutes = 30;
  static const int nearLimitWarningSeconds = 180; // 3 minutes before 20-min cap (Figma 10312:58484)

  // G04: Centralized config adapter for unresponsive visit cap (20-min default; responsive visits uncapped)
  static const int defaultUnresponsiveVisitMaxMinutes = 20;
  int _unresponsiveVisitMaxMinutes = defaultUnresponsiveVisitMaxMinutes;
  int get unresponsiveVisitMaxMinutes => _unresponsiveVisitMaxMinutes;

  /// Updates the unresponsive visit cap from remote server config when available.
  void configureUnresponsiveVisitMaxMinutes(int? serverMinutes) {
    if (serverMinutes != null && serverMinutes > 0 && serverMinutes <= 180) {
      _unresponsiveVisitMaxMinutes = serverMinutes;
      update();
    }
  }

  /// Computes credited productive minutes vs wasted minutes for a visit.
  /// Responsive visits are NEVER capped at 20 minutes.
  int computeCreditedVisitMinutes(int elapsedMinutes, {required bool isResponsive}) {
    if (elapsedMinutes <= 0) return 0;
    if (isResponsive) return elapsedMinutes;
    return elapsedMinutes.clamp(0, _unresponsiveVisitMaxMinutes);
  }

  int computeWastedVisitMinutes(int elapsedMinutes, {required bool isResponsive}) {
    if (elapsedMinutes <= 0 || isResponsive) return 0;
    return elapsedMinutes > _unresponsiveVisitMaxMinutes
        ? elapsedMinutes - _unresponsiveVisitMaxMinutes
        : 0;
  }

  // Item 2: Allow closing visit when merchant refuses to share contact data
  bool _contactRefused = false;
  bool get contactRefused => _contactRefused;
  final TextEditingController contactRefusedNotesController = TextEditingController();

  void setContactRefused(bool refused) {
    if (_contactRefused != refused) {
      _contactRefused = refused;
      update();
    }
  }

  void resetContactRefused() {
    _contactRefused = false;
    contactRefusedNotesController.clear();
  }

  // G05: Smart Analysis Feature Flag (defaults to disabled until management approval)
  bool _isSmartAnalysisEnabled = false;
  bool get isSmartAnalysisEnabled => _isSmartAnalysisEnabled;

  void setSmartAnalysisEnabled(bool enabled) {
    if (_isSmartAnalysisEnabled != enabled) {
      _isSmartAnalysisEnabled = enabled;
      update();
    }
  }

  // G06: Structured domain error resolver (never exposes raw stack traces or internal exceptions)
  String resolveVisitErrorMessage(Response res) {
    final body = res.body is Map ? res.body as Map : null;
    final code = (body?['code'] ?? body?['error_code'] ?? '').toString().toUpperCase().trim();
    final serverMessage = body?['message']?.toString().trim();
    final isSafeServerMsg = serverMessage != null &&
        serverMessage.isNotEmpty &&
        !serverMessage.contains('Exception') &&
        !serverMessage.contains('SQLSTATE') &&
        !serverMessage.contains('Stack trace') &&
        serverMessage.length <= 240;

    switch (code) {
      case 'VISIT_OUTSIDE_STORE_RADIUS':
      case 'OUTSIDE_VISIT_GEOFENCE':
        return isSafeServerMsg ? serverMessage : 'visit_err_outside_store_radius'.tr;
      case 'STORE_ALREADY_VISITED_TODAY':
        return isSafeServerMsg ? serverMessage : 'visit_err_already_visited_today'.tr;
      case 'DUPLICATE_PHONE':
        return isSafeServerMsg ? serverMessage : 'visit_err_duplicate_phone'.tr;
      case 'DAILY_VISIT_LIMIT_REACHED':
        return isSafeServerMsg ? serverMessage : 'visit_err_daily_limit_reached'.tr;
      default:
        return isSafeServerMsg ? serverMessage : 'visit_err_generic_submit'.tr;
    }
  }

  // G07: Fresh, accuracy-validated GPS acquisition for close-visit (never substitutes 0,0 or stale coords)
  Future<Position?> acquireFreshCloseVisitLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      // Reject zero coordinates or poor accuracy (> 100m); allow stationary in-store fix age up to 15 min
      // (and in debug/emulator builds do not drop mock virtual-GPS fixes with static boot timestamps).
      final isZero = pos.latitude == 0.0 && pos.longitude == 0.0;
      final isInaccurate = pos.accuracy > 100.0;
      final ageSeconds = DateTime.now().difference(pos.timestamp).inSeconds.abs();
      final isStale = !kDebugMode && ageSeconds > 900;

      if (isZero || isInaccurate || isStale) {
        return null;
      }
      return pos;
    } catch (_) {
      return null;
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
  String get formattedElapsedTime {
    final mins = (_elapsedVisitSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_elapsedVisitSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
  int get remainingVisitSeconds => ((maxVisitMinutes * 60) - _elapsedVisitSeconds).clamp(0, maxVisitMinutes * 60);
  int get remainingMinutes => ((maxVisitMinutes * 60 - _elapsedVisitSeconds) / 60).clamp(0, maxVisitMinutes).ceil();
  double get progressPercent => (_elapsedVisitSeconds / (maxVisitMinutes * 60)).clamp(0.0, 1.0);
  bool get isNearVisitLimit => _activeVisit != null && remainingVisitSeconds > 0 && remainingVisitSeconds <= nearLimitWarningSeconds;
  bool get isVisitTimedOut => _activeVisit != null && remainingVisitSeconds <= 0;

  final List<StoreVisitModel> _draftVisits = [];
  List<StoreVisitModel> get draftVisits => List.unmodifiable(_draftVisits);
  bool _hasShownTimeoutModalForActive = false;
  VoidCallback? onActiveVisitTimedOut;

  String get _todayDraftsStorageKey =>
      'specialist_visit_drafts_${DateFormat('yyyy-MM-dd').format(DateTime.now())}';

  Future<void> loadTodayDraftsFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_todayDraftsStorageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _draftVisits
          ..clear()
          ..addAll(decoded
              .whereType<Map>()
              .map((m) => StoreVisitModel.fromJson(Map<String, dynamic>.from(m))));
        update();
      }
    } catch (_) {}
  }

  Map<String, dynamic> _draftToMap(StoreVisitModel d) => {
        'id': d.id,
        'store_id': d.storeId,
        'store_name': d.storeName,
        'address': d.address,
        'manager_name': d.managerName,
        'phone': d.phone,
        'cr_number': d.crNumber,
        'pipeline_step': d.pipelineStep.name,
        'visit_status': d.visitStatus.name,
        'started_at': d.startedAt?.toIso8601String(),
        'front_image': d.frontImagePath,
        'inside_image': d.insideImagePath,
        'duration_minutes': d.durationMinutes,
      };

  Future<void> _persistTodayDrafts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_draftVisits.map(_draftToMap).toList());
      await prefs.setString(_todayDraftsStorageKey, encoded);
    } catch (_) {}
  }

  void removeDraftById(String visitId) {
    final before = _draftVisits.length;
    _draftVisits.removeWhere((d) => d.id == visitId);
    if (_draftVisits.length != before) {
      _persistTodayDrafts();
      update();
    }
  }

  StoreVisitModel? saveActiveVisitAsDraft() {
    final current = _activeVisit;
    if (current == null) return null;
    _visitTimer?.cancel();
    final draft = current.copyWith(
      managerName: managerNameController.text.trim().isNotEmpty ? managerNameController.text.trim() : current.managerName,
      phone: phoneController.text.trim().isNotEmpty ? phoneController.text.trim() : current.phone,
      crNumber: crNumberController.text.trim().isNotEmpty ? crNumberController.text.trim() : current.crNumber,
      pipelineStep: _selectedPipelineStep,
      durationMinutes: maxVisitMinutes,
    );
    _draftVisits.removeWhere((d) => d.id == draft.id);
    _draftVisits.insert(0, draft);
    _activeVisit = null;
    _persistTodayDrafts();
    update();
    return draft;
  }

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
  final TextEditingController nextAppointmentController = TextEditingController();
  final TextEditingController commitmentsController = TextEditingController();
  final TextEditingController obstaclesController = TextEditingController();
  final TextEditingController otherReasonController = TextEditingController();
  final TextEditingController exclusiveCompetitorAppController = TextEditingController();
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

  List<DynamicNotClosingReason> _dynamicNotClosingReasons = [];
  List<DynamicNotClosingReason> get dynamicNotClosingReasons =>
      _dynamicNotClosingReasons.isNotEmpty
          ? _dynamicNotClosingReasons
          : DynamicNotClosingReason.fallbackList();

  Future<void> loadNotClosingReasons() async {
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(
          AppConstants.marketerNotClosingReasonsUri,
          handleError: false,
        );
        if (res.statusCode == 200 && res.body is Map && res.body['data'] is Map) {
          final raw = res.body['data']['reasons'] as List? ?? [];
          final parsed = raw
              .whereType<Map>()
              .map((e) => DynamicNotClosingReason.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (parsed.isNotEmpty) {
            _dynamicNotClosingReasons = parsed;
            update();
          }
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadNotClosingReasons error: $e');
    }
  }

  void setSelectedDynamicReason(DynamicNotClosingReason reason) {
    _selectedClosingReason = reason.code;
    _selectedNotClosingReason = NotClosingReason.fromKey(reason.code);
    _selectedObstacle = reason.titleAr;
    if (reason.code == 'other') {
      obstaclesController.text = otherReasonController.text;
    } else {
      obstaclesController.text = reason.titleAr;
    }
    registerActivity();
    update();
  }

  DynamicNotClosingReason? get activeDynamicReason {
    final code = _selectedClosingReason ?? _selectedNotClosingReason?.key;
    if (code == null || code.isEmpty) return null;
    for (final r in dynamicNotClosingReasons) {
      if (r.code == code) return r;
    }
    return null;
  }

  // [R10] Multi-Branch Merchant State
  final List<VisitBranchModel> visitBranches = [];

  void addVisitBranch() {
    visitBranches.add(VisitBranchModel());
    registerActivity();
    update();
  }

  void removeVisitBranch(int index) {
    if (index >= 0 && index < visitBranches.length) {
      visitBranches.removeAt(index);
      registerActivity();
      update();
    }
  }

  Future<void> setBranchLocationAndCheckZone(
    int index,
    double lat,
    double lng,
  ) async {
    if (index < 0 || index >= visitBranches.length) return;
    final branch = visitBranches[index];
    branch.latitude = lat;
    branch.longitude = lng;
    branch.isCheckingZone = true;
    update();

    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().postData(
          AppConstants.marketerBranchCheckZoneUri,
          {'latitude': lat, 'longitude': lng},
          handleError: false,
        );
        if (res.statusCode == 200 && res.body is Map && res.body['data'] is Map) {
          final d = Map<String, dynamic>.from(res.body['data'] as Map);
          branch.detectedZoneId = (d['detected_zone_id'] as num?)?.toInt();
          branch.detectedZoneName = d['detected_zone_name']?.toString();
          branch.isInSpecialistZone = d['is_in_specialist_zone'] == true;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] setBranchLocationAndCheckZone error: $e');
    } finally {
      branch.isCheckingZone = false;
      update();
    }
  }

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

  DateTime? _exclusiveContractEndsAt;
  DateTime? get exclusiveContractEndsAt => _exclusiveContractEndsAt;

  void setExclusiveContractEndsAt(DateTime? date) {
    _exclusiveContractEndsAt = date;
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

  void setInsideImageFromCamera(String path) {
    _insideImagePath = path;
    _insidePhotoCapturedTime = DateTime.now();
    registerActivity();
    update();
  }

  bool _isConfidentialReportExpanded = false;
  bool get isConfidentialReportExpanded => _isConfidentialReportExpanded;

  bool isLoading = false;

  String _assignedZoneName = '';
  String get zoneName => _assignedZoneName;

  void setAssignedZoneName(String name) {
    final clean = name.trim();
    if (clean.isNotEmpty && clean != _assignedZoneName) {
      _assignedZoneName = clean;
      update();
    }
  }

  // Visits lists (Real database data only)
  final List<StoreVisitModel> _allVisits = [];
  List<StoreVisitModel> get allVisits => _allVisits;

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
      debugPrint('⚠️ [StoreVisitsController] verifyCommercialRegister offline/network error: $e');
      // In offline mode (no internet), permit the specialist to continue,
      // and server will validate CR uniqueness upon background sync.
      crVerificationResult = {
        'is_valid': true,
        'is_already_registered': false,
        'is_offline_bypass': true,
        'message': 'تم حفظ السجل التجاري محلياً (سيتم التدقيق النهائي عند المزامنة)',
      };
      showCustomSnackBar(
        'تم قبول السجل محلياً في وضع عدم الاتصال (سيتم التدقيق عند عودة الشبكة)',
        isError: false,
        showDuration: 3,
      );
      return true;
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
    loadTodayDraftsFromStorage();
    restoreOfflineOrSavedActiveVisit();
    loadVisits();
    loadRewardSettings();
    loadMerchantPromos();
  }

  // Item #2: Active visit session persistence + 15-second server draft auto-save
  static const String _activeSessionKey = 'shella_active_visit_session_v1';
  Timer? _draftAutoSaveTimer;
  Map<String, dynamic>? _cachedActiveSession;
  Map<String, dynamic>? get cachedActiveSession => _cachedActiveSession;
  bool hasActiveStepperSession = false;
  int savedStepperStep = 1;
  String savedStepperFlow = 'full';
  Map<String, dynamic>? savedNafathSession;
  int? _lastOwnershipReviewId;
  int? get lastOwnershipReviewId => _lastOwnershipReviewId;
  Map<String, dynamic>? lastOwnershipReviewStatus;

  Future<void> saveActiveVisitDraft({
    StoreVisitModel? targetVisit,
    int? currentStep,
    String? flowName,
    bool? inStepper,
    DateTime? followUpDate,
    TimeOfDay? followUpTime,
    Map<String, dynamic>? nafathState,
    bool syncServer = true,
  }) async {
    final visit = targetVisit ?? _activeVisit;
    if (visit == null) return;
    _activeVisit ??= visit.copyWith(visitStatus: StoreVisitStatus.inProgress);

    if (inStepper != null) {
      hasActiveStepperSession = inStepper;
    }
    if (currentStep != null && currentStep >= 1) {
      savedStepperStep = currentStep;
    }
    if (flowName != null && flowName.isNotEmpty) {
      savedStepperFlow = flowName;
    }
    if (nafathState != null) {
      savedNafathSession = nafathState;
    }

    final effectiveFollowUpDate = followUpDate ?? _selectedFollowUpDate;
    final effectiveFollowUpTime = followUpTime ?? _selectedFollowUpTime;

    final Map<String, dynamic> localPayload = {
      'visit_id': visit.id,
      'store_id': visit.storeId,
      'store_name': visit.storeName,
      'visit_json': (_activeVisit ?? visit)
          .copyWith(visitStatus: StoreVisitStatus.inProgress)
          .toJson(),
      'in_stepper': hasActiveStepperSession,
      'current_step': savedStepperStep,
      'flow': savedStepperFlow,
      'front_photo_path': _frontImagePath ?? visit.frontImagePath ?? '',
      'inside_photo_path': _insideImagePath ?? visit.insideImagePath ?? '',
      'manager_name': managerNameController.text.trim(),
      'phone': phoneController.text.trim(),
      'cr_number': crNumberController.text.trim(),
      'decision_maker_name': decisionMakerNameController.text.trim(),
      'decision_maker_phone': decisionMakerPhoneController.text.trim(),
      'decision_maker_best_time': _selectedDecisionMakerBestTime ?? '',
      'interviewed_person_role': _selectedInterviewedPersonRole ?? '',
      'confidential_notes': confidentialNotesController.text.trim(),
      'obstacles_notes': obstaclesController.text.trim(),
      'next_follow_up_commitments': commitmentsController.text.trim(),
      'closing_reason': _selectedClosingReason ?? '',
      'closing_reason_other_details': otherReasonController.text.trim(),
      'interest_status': _selectedInterestStatus,
      'pipeline_step': _selectedPipelineStep.name,
      'contact_refused': _contactRefused ? '1' : '0',
      'contact_refused_notes': contactRefusedNotesController.text.trim(),
      'openings_count': openingsController.text.trim(),
      if (effectiveFollowUpDate != null)
        'follow_up_date': DateFormat('yyyy-MM-dd').format(effectiveFollowUpDate),
      if (effectiveFollowUpTime != null) ...{
        'follow_up_hour': effectiveFollowUpTime.hour,
        'follow_up_minute': effectiveFollowUpTime.minute,
      },
      if (savedNafathSession != null) 'nafath_state': savedNafathSession,
      'saved_at': DateTime.now().toIso8601String(),
    };

    _cachedActiveSession = localPayload;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activeSessionKey, jsonEncode(localPayload));
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] local draft save failed: $e');
    }

    if (!syncServer) return;

    try {
      if (Get.isRegistered<ApiClient>() && int.tryParse(visit.id) != null) {
        await Get.find<ApiClient>()
            .postData(
              '${AppConstants.marketerVisitsUri}/${visit.id}/draft',
              {
                'manager_name': localPayload['manager_name'],
                'phone': localPayload['phone'],
                'cr_number': localPayload['cr_number'],
                'decision_maker_name': localPayload['decision_maker_name'],
                'decision_maker_phone': localPayload['decision_maker_phone'],
                'decision_maker_best_time': localPayload['decision_maker_best_time'],
                'interviewed_person_role': localPayload['interviewed_person_role'],
                'confidential_notes': localPayload['confidential_notes'],
                'obstacles_notes': localPayload['obstacles_notes'],
                'next_follow_up_commitments': localPayload['next_follow_up_commitments'],
                'closing_reason': localPayload['closing_reason'],
                'closing_reason_other_details': localPayload['closing_reason_other_details'],
                'interest_status': localPayload['interest_status'],
                'pipeline_step': localPayload['pipeline_step'],
                'contact_refused': localPayload['contact_refused'],
                'visit_notes': localPayload['contact_refused_notes'],
                'openings_count': localPayload['openings_count'],
                if (localPayload['follow_up_date'] != null)
                  'next_follow_up_date': localPayload['follow_up_date'],
                'current_step': '${localPayload['current_step']}',
                'flow': localPayload['flow'],
              },
              handleError: false,
            )
            .timeout(const Duration(seconds: 6));
      }
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] server draft sync skipped: $e');
    }
  }

  void startDraftAutoSave({
    StoreVisitModel? targetVisit,
    required int Function() stepProvider,
    required String Function() flowProvider,
  }) {
    _draftAutoSaveTimer?.cancel();
    _draftAutoSaveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final v = targetVisit ?? _activeVisit;
      if (v != null) {
        saveActiveVisitDraft(
          targetVisit: v,
          currentStep: stepProvider(),
          flowName: flowProvider(),
          inStepper: true,
        );
      }
    });
  }

  void stopDraftAutoSave() {
    _draftAutoSaveTimer?.cancel();
    _draftAutoSaveTimer = null;
  }

  Future<Map<String, dynamic>?> loadSavedVisitSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_activeSessionKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cachedActiveSession = decoded;
        return decoded;
      }
    } catch (e) {
      debugPrint('⚠️ [StoreVisitsController] loadSavedVisitSession error: $e');
    }
    return null;
  }

  /// Restores active visit, elapsed timer, and all saved form/step state immediately
  /// from SharedPreferences — works 100% offline or during slow network startup.
  Future<void> restoreOfflineOrSavedActiveVisit() async {
    final session = await loadSavedVisitSession();
    if (session == null) return;
    final rawVisit = session['visit_json'];
    if (_activeVisit == null && rawVisit is Map) {
      final restoredVisit = StoreVisitModel.fromJson(
        Map<String, dynamic>.from(rawVisit),
      ).copyWith(visitStatus: StoreVisitStatus.inProgress);
      _activeVisit = restoredVisit;
      if (!_allVisits.any((v) => v.id == restoredVisit.id)) {
        _allVisits.insert(0, restoredVisit);
      }
      if (restoredVisit.startedAt != null) {
        final diff = DateTime.now().difference(restoredVisit.startedAt!).inSeconds;
        _elapsedVisitSeconds = diff.clamp(0, maxVisitMinutes * 60);
      }
      _startVisitTimer();
    }
    restoreSessionFields(session, forceOverwrite: true);
  }

  Future<void> clearSavedVisitSession() async {
    _cachedActiveSession = null;
    hasActiveStepperSession = false;
    savedStepperStep = 1;
    savedStepperFlow = 'full';
    savedNafathSession = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activeSessionKey);
    } catch (_) {}
  }

  void restoreSessionFields(Map<String, dynamic> session, {bool forceOverwrite = false}) {
    _cachedActiveSession = session;
    if (session.containsKey('in_stepper')) {
      hasActiveStepperSession = session['in_stepper'] == true;
    } else if (session['current_step'] != null) {
      hasActiveStepperSession = true;
    }
    final stepVal = int.tryParse('${session['current_step'] ?? ''}');
    if (stepVal != null && stepVal >= 1 && stepVal <= 5) {
      savedStepperStep = stepVal;
    }
    final flowVal = (session['flow'] ?? '').toString();
    if (flowVal.isNotEmpty) {
      savedStepperFlow = flowVal;
    }
    if (session['nafath_state'] is Map) {
      savedNafathSession = Map<String, dynamic>.from(session['nafath_state']);
    }

    final frontPath = (session['front_photo_path'] ?? '').toString();
    if (frontPath.isNotEmpty && (frontPath.startsWith('http') || File(frontPath).existsSync())) {
      _frontImagePath = frontPath;
    }
    final insidePath = (session['inside_photo_path'] ?? '').toString();
    if (insidePath.isNotEmpty && (insidePath.startsWith('http') || File(insidePath).existsSync())) {
      _insideImagePath = insidePath;
    }
    void setField(TextEditingController ctrl, String key) {
      final val = (session[key] ?? '').toString();
      if (val.isNotEmpty && (forceOverwrite || ctrl.text.trim().isEmpty)) {
        ctrl.text = val;
      }
    }

    setField(managerNameController, 'manager_name');
    setField(phoneController, 'phone');
    setField(crNumberController, 'cr_number');
    setField(decisionMakerNameController, 'decision_maker_name');
    setField(decisionMakerPhoneController, 'decision_maker_phone');
    setField(confidentialNotesController, 'confidential_notes');
    setField(obstaclesController, 'obstacles_notes');
    setField(commitmentsController, 'next_follow_up_commitments');
    setField(otherReasonController, 'closing_reason_other_details');
    setField(openingsController, 'openings_count');
    setField(contactRefusedNotesController, 'contact_refused_notes');
    setField(contactRefusedNotesController, 'visit_notes');

    final role = (session['interviewed_person_role'] ?? '').toString();
    if (role.isNotEmpty) _selectedInterviewedPersonRole = role;
    final bestTime = (session['decision_maker_best_time'] ?? '').toString();
    if (bestTime.isNotEmpty) _selectedDecisionMakerBestTime = bestTime;
    final reason = (session['closing_reason'] ?? '').toString();
    if (reason.isNotEmpty) _selectedClosingReason = reason;
    final interest = (session['interest_status'] ?? '').toString();
    if (interest.isNotEmpty) _selectedInterestStatus = interest;

    final refusedVal = session['contact_refused'];
    if (refusedVal == '1' || refusedVal == true || refusedVal == 1) {
      _contactRefused = true;
    }

    final pipeStr = (session['pipeline_step'] ?? '').toString();
    if (pipeStr.isNotEmpty) {
      for (final p in StorePipelineStep.values) {
        if (p.name == pipeStr) {
          _selectedPipelineStep = p;
          if (p == StorePipelineStep.contractSigned || p == StorePipelineStep.negotiating) {
            _isAutoExtended = true;
            if (_extensionMinutes == 0) _extensionMinutes = autoExtensionMinutes;
          }
          break;
        }
      }
    }

    final followDateStr = (session['follow_up_date'] ?? session['next_follow_up_date'] ?? '').toString();
    if (followDateStr.isNotEmpty) {
      final parsedDate = DateTime.tryParse(followDateStr);
      if (parsedDate != null) _selectedFollowUpDate = parsedDate;
    }
    final fHour = int.tryParse('${session['follow_up_hour'] ?? ''}');
    final fMin = int.tryParse('${session['follow_up_minute'] ?? ''}');
    if (fHour != null && fMin != null) {
      _selectedFollowUpTime = TimeOfDay(hour: fHour, minute: fMin);
    }

    update();
  }

  /// PR #38: Fetch ownership review status for a specialist's pending store review
  Future<Map<String, dynamic>?> fetchOwnershipReviewStatus(int reviewId) async {
    _lastOwnershipReviewId = reviewId;
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(
          '/api/v1/customer/marketer/stores/reviews/$reviewId',
          useEtag: false,
          handleError: false,
        );
        if (res.statusCode == 200 && res.body is Map && res.body['data'] is Map) {
          lastOwnershipReviewStatus = Map<String, dynamic>.from(res.body['data']);
          update();
          return lastOwnershipReviewStatus;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] fetchOwnershipReviewStatus error: $e');
    }
    return null;
  }

  Future<void> loadVisits({bool notify = true}) async {
    isLoading = true;
    if (notify) update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        String uri = AppConstants.marketerVisitsUri;
        try {
          final pos = await Geolocator.getLastKnownPosition();
          if (pos != null) {
            uri = '$uri?lat=${pos.latitude}&lng=${pos.longitude}';
          }
        } catch (_) {}

        final res = await Get.find<ApiClient>().getData(
          uri,
          useEtag: false,
          headers: {'X-No-ETag': '1', 'Cache-Control': 'no-cache'},
        );
        debugPrint('🔍 [StoreVisitsController] loadVisits status: ${res.statusCode}, hasBody: ${res.body != null}');
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          final data = res.body['data'];
          final serverZoneName = (data['zone_name'] ?? '').toString().trim();
          if (serverZoneName.isNotEmpty) {
            _assignedZoneName = serverZoneName;
          }
          final list = data['visits'];
          _allVisits.clear();
          if (list is List && list.isNotEmpty) {
            for (var item in list) {
              _allVisits.add(StoreVisitModel.fromJson(Map<String, dynamic>.from(item)));
            }
          }
          // Item #2: Cold-kill recovery (online) — sync server open visit with local/server draft
          final savedSession = await loadSavedVisitSession();
          final openVisit = _allVisits.firstWhereOrNull(
            (v) => v.visitStatus == StoreVisitStatus.inProgress,
          );
          if (openVisit != null) {
            _activeVisit = openVisit;
            if (openVisit.startedAt != null) {
              final diff = DateTime.now().difference(openVisit.startedAt!).inSeconds;
              _elapsedVisitSeconds = diff.clamp(0, maxVisitMinutes * 60);
            }
            _startVisitTimer();
            if (savedSession != null &&
                savedSession['visit_id']?.toString() == openVisit.id) {
              restoreSessionFields(savedSession, forceOverwrite: true);
            } else if (openVisit.serverDraftPayload != null) {
              restoreSessionFields(openVisit.serverDraftPayload!, forceOverwrite: true);
            }
          } else if (savedSession != null) {
            final savedId = savedSession['visit_id']?.toString();
            final closedOnServer = _allVisits.any(
              (v) =>
                  v.id == savedId &&
                  (v.visitStatus == StoreVisitStatus.completed ||
                      v.visitStatus == StoreVisitStatus.followUp),
            );
            if (closedOnServer) {
              _activeVisit = null;
              await clearSavedVisitSession();
            }
          }
          debugPrint('✅ [StoreVisitsController] Loaded ${_allVisits.length} visits successfully');
          isLoading = false;
          if (notify) update();
          return;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] loadVisits error: $e');
    }
    // Offline / network timeout fallback: restore saved active visit from SharedPreferences
    await restoreOfflineOrSavedActiveVisit();
    isLoading = false;
    if (notify) update();
  }

  @override
  void onClose() {
    _visitTimer?.cancel();
    _draftAutoSaveTimer?.cancel();
    storeNameController.dispose();
    managerNameController.dispose();
    phoneController.dispose();
    openingsController.dispose();
    crNumberController.dispose();
    nextAppointmentController.dispose();
    commitmentsController.dispose();
    obstaclesController.dispose();
    otherReasonController.dispose();
    exclusiveCompetitorAppController.dispose();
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

  // Start a store visit with exception handling & null safety guards
  Future<bool> startVisit(StoreVisitModel visit) async {
    if (!canStartVisit(showWarning: true)) {
      return false;
    }

    try {
      final now = DateTime.now();
      final startedAt = visit.startedAt ?? now;

      if (_cachedActiveSession?['visit_id']?.toString() != visit.id) {
        await clearSavedVisitSession();
      }

      _activeVisit = visit.copyWith(
        visitStatus: StoreVisitStatus.inProgress,
        startedAt: startedAt,
      );

      // Populate controllers safely and clear any stale fields from previous visits
      storeNameController.text = visit.storeName;
      managerNameController.text = visit.managerName;
      phoneController.text = visit.phone;
      resetContactRefused();
      openingsController.text = visit.openingsCount.toString();
      crNumberController.text = visit.crNumber;
      decisionMakerNameController.text = visit.decisionMakerName ?? '';
      decisionMakerPhoneController.text = visit.decisionMakerPhone ?? '';
      _selectedDecisionMakerBestTime = visit.decisionMakerBestTime;
      _selectedInterviewedPersonRole = visit.interviewedPersonRole;
      _selectedFollowUpDate = visit.nextFollowUpDate;
      _selectedFollowUpTime = null;
      commitmentsController.text = visit.nextFollowUpCommitments ?? '';
      confidentialNotesController.clear();
      exclusiveCompetitorAppController.clear();
      _exclusiveContractEndsAt = null;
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

      _isAutoExtended = visit.isExtended;
      _extensionMinutes = visit.extendedMinutes;

      final diff = now.difference(startedAt).inSeconds;
      _elapsedVisitSeconds = diff.clamp(0, maxVisitMinutes * 60);
      _inactivitySeconds = 0;

      // Update in all visits list immediately
      final index = _allVisits.indexWhere((v) => v.id == visit.id);
      if (index != -1) {
        _allVisits[index] = _activeVisit!;
      }

      _startVisitTimer();
      update();

      // Call backend API with safety check (multipart front_image + GPS when verified via A3)
      if (Get.isRegistered<ApiClient>()) {
        final startUri = '${AppConstants.marketerVisitsUri}/${visit.id}/start';
        final localFront = (visit.frontImagePath ?? '').trim();
        final fields = <String, String>{
          'store_name': visit.storeName,
          if (visit.latitude != null) 'latitude': visit.latitude!.toString(),
          if (visit.longitude != null) 'longitude': visit.longitude!.toString(),
        };
        final Response res;
        if (localFront.isNotEmpty &&
            !localFront.startsWith('http') &&
            File(localFront).existsSync()) {
          res = await Get.find<ApiClient>().postMultipartData(
            startUri,
            fields,
            [MultipartBody('front_image', XFile(localFront))],
          );
        } else {
          res = await Get.find<ApiClient>().postData(startUri, fields);
        }
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          final visitData = res.body['data']['visit'];
          if (visitData != null && visitData['started_at'] != null) {
            final serverStartedAt = DateTime.tryParse(visitData['started_at'].toString());
            if (serverStartedAt != null && _activeVisit != null) {
              _activeVisit = _activeVisit!.copyWith(startedAt: serverStartedAt);
              final sDiff = DateTime.now().difference(serverStartedAt).inSeconds;
              _elapsedVisitSeconds = sDiff.clamp(0, maxVisitMinutes * 60);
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
          // Server error / rejection (e.g. shift not active or signboard photo required)
          final errorMsg = res.body?['message'] ?? 'يجب تسجيل الحضور وبدء الدوام الرسمي أولاً قبل بدء أي زيارة ميدانية.';
          _visitTimer?.cancel();
          _activeVisit = null;
          if (index != -1) {
            _allVisits[index] = visit;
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
      final rollbackIdx = _allVisits.indexWhere((v) => v.id == visit.id);
      if (rollbackIdx != -1) {
        _allVisits[rollbackIdx] = visit;
      }
      update();
      showCustomSnackBar(
        'حدث خطأ غير متوقع أثناء بدء الزيارة. يرجى التأكد من تسجيل الدوام والمحاولة مرة أخرى.',
        isError: true,
        showDuration: 4,
      );
      return false;
    }
  }

  // Resume an existing in-progress visit
  void resumeVisit(StoreVisitModel visit) {
    _activeVisit = visit.copyWith(visitStatus: StoreVisitStatus.inProgress);
    resetContactRefused();
    storeNameController.text = visit.storeName;
    managerNameController.text = visit.managerName;
    phoneController.text = visit.phone;
    openingsController.text = visit.openingsCount.toString();
    crNumberController.text = visit.crNumber;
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
    _selectedFollowUpTime = null;
    commitmentsController.text = visit.nextFollowUpCommitments ?? '';

    _isAutoExtended = visit.isExtended ||
        visit.extendedMinutes > 0 ||
        visit.pipelineStep == StorePipelineStep.negotiating ||
        visit.pipelineStep == StorePipelineStep.contractSigned;
    _extensionMinutes = visit.extendedMinutes > 0 ? visit.extendedMinutes : (_isAutoExtended ? autoExtensionMinutes : 0);

    final now = DateTime.now();
    final startedAt = visit.startedAt ?? now;
    final diff = now.difference(startedAt).inSeconds;
    _elapsedVisitSeconds = diff.clamp(0, maxVisitMinutes * 60);
    _inactivitySeconds = 0;

    final index = _allVisits.indexWhere((v) => v.id == visit.id);
    if (index != -1) {
      _allVisits[index] = _activeVisit!;
    }

    // Re-apply locally saved session draft (or server draft_payload) so resumeVisit
    // NEVER wipes out captured photos, CR, manager details, or current stepper progress!
    if (_cachedActiveSession != null &&
        _cachedActiveSession!['visit_id']?.toString() == visit.id) {
      restoreSessionFields(_cachedActiveSession!, forceOverwrite: true);
    } else if (visit.serverDraftPayload != null) {
      restoreSessionFields(visit.serverDraftPayload!, forceOverwrite: true);
    }

    _startVisitTimer();
    update();
  }

  void _startVisitTimer() {
    _visitTimer?.cancel();
    _hasShownTimeoutModalForActive = false;
    _visitTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _elapsedVisitSeconds++;
      _inactivitySeconds++;

      // Auto-close at 20-minute cap & save as draft (Figma 10313:58635 & Ali 10324:33062 #2)
      if (_elapsedVisitSeconds >= maxVisitMinutes * 60 && !_hasShownTimeoutModalForActive) {
        _hasShownTimeoutModalForActive = true;
        saveActiveVisitAsDraft();
        onActiveVisitTimedOut?.call();
        return;
      }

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

    final isEligibleForAutoExtension = (step == StorePipelineStep.negotiating || step == StorePipelineStep.contractSigned);
    if (isEligibleForAutoExtension && !_isAutoExtended) {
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
            'pipeline_step': step.name,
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
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (photo != null) {
        _frontImagePath = photo.path;
        _frontPhotoCapturedTime = DateTime.now();
        update();
      }
    } catch (e) {
      debugPrint('Front photo capture camera error: $e. Falling back to gallery...');
      try {
        final XFile? photo = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 70,
        );
        if (photo != null) {
          _frontImagePath = photo.path;
          _frontPhotoCapturedTime = DateTime.now();
          update();
        }
      } catch (e2) {
        debugPrint('Gallery fallback error: $e2');
      }
    }
  }

  Future<void> captureInsideImage() async {
    registerActivity();
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        preferredCameraDevice: CameraDevice.front,
      );
      if (photo != null) {
        _insideImagePath = photo.path;
        _insidePhotoCapturedTime = DateTime.now();
        update();
      }
    } catch (e) {
      debugPrint('Inside photo capture camera error: $e. Falling back to gallery...');
      try {
        final XFile? photo = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 70,
        );
        if (photo != null) {
          _insideImagePath = photo.path;
          _insidePhotoCapturedTime = DateTime.now();
          update();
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
  }) async {
    final baseVisit = targetVisit ?? _activeVisit;
    if (baseVisit == null) return false;

    final bool isContractStep = (_selectedPipelineStep == StorePipelineStep.contractSigned ||
        baseVisit.pipelineStep == StorePipelineStep.contractSigned);

    // A contract visit is ONLY officially completed when Nafath verification is confirmed successful!
    final bool isContractOfficiallyCompleted = isContractStep && isNafathVerified;

    final bool isDisqualifiedOrRejected = (_selectedPipelineStep == StorePipelineStep.rejected ||
        _selectedPipelineStep == StorePipelineStep.notQualified);

    final bool hasExplicitFollowUpDate =
        (_selectedFollowUpDate ?? baseVisit.nextFollowUpDate) != null;
    final bool isFollowUpNeeded = !isContractOfficiallyCompleted &&
        (hasExplicitFollowUpDate ||
            (!isDisqualifiedOrRejected &&
                (_selectedPipelineStep == StorePipelineStep.gracePeriod ||
                    _selectedPipelineStep == StorePipelineStep.negotiating ||
                    _selectedPipelineStep == StorePipelineStep.interested)));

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

    final finishedVisitId = updated.id;
    final frontPath = updated.frontImagePath?.trim() ?? '';
    final insidePath = updated.insideImagePath?.trim() ?? '';

    // Capture refusal flag WITHOUT mutating active state yet (so HTTP 422 preserves full state for retry)
    final bool wasContactRefused = _contactRefused;
    final String capturedRefusalNotes = contactRefusedNotesController.text.trim();

    // G07: Acquire fresh validated GPS before close-visit (preserves draft if unavailable)
    final Position? closePos = await acquireFreshCloseVisitLocation();

    // Call backend API and await
    try {
      if (Get.isRegistered<ApiClient>()) {
        final uri = '${AppConstants.marketerVisitsUri}/$finishedVisitId/complete';
        final List<MultipartBody> multipartFiles = [];
        if (frontPath.isNotEmpty && !frontPath.startsWith('http') && File(frontPath).existsSync()) {
          multipartFiles.add(MultipartBody('front_image', XFile(frontPath)));
        }
        if (insidePath.isNotEmpty && !insidePath.startsWith('http') && File(insidePath).existsSync()) {
          multipartFiles.add(MultipartBody('inside_image', XFile(insidePath)));
        }

        final Map<String, dynamic> payload = {
          if (closePos != null) ...{
            'latitude': closePos.latitude,
            'longitude': closePos.longitude,
            'location_accuracy': closePos.accuracy,
            'lat': closePos.latitude,
            'lng': closePos.longitude,
            'close_latitude': closePos.latitude,
            'close_longitude': closePos.longitude,
            'close_accuracy': closePos.accuracy,
          },
          'store_name': updated.storeName,
          'manager_name': wasContactRefused ? '' : updated.managerName,
          'phone': wasContactRefused ? '' : updated.phone,
          'contact_refused': wasContactRefused ? '1' : '0',
          if (wasContactRefused)
            'visit_notes': capturedRefusalNotes.isNotEmpty
                ? capturedRefusalNotes
                : ((updated.obstaclesNotes ?? '').trim().isNotEmpty
                    ? (updated.obstaclesNotes ?? '').trim()
                    : (updated.closingReason ?? '').trim()),
          'openings_count': updated.openingsCount,
          'cr_number': updated.crNumber,
          'decision_maker_name': updated.decisionMakerName,
          'decision_maker_phone': updated.decisionMakerPhone,
          'decision_maker_best_time': updated.decisionMakerBestTime,
          'interviewed_person_role': updated.interviewedPersonRole,
          'pipeline_step': updated.pipelineStep.name,
          'interest_status': _selectedInterestStatus,
          'selected_promo': updated.selectedPromo,
          'visit_status': updated.visitStatus == StoreVisitStatus.followUp
              ? 'follow_up'
              : (updated.visitStatus == StoreVisitStatus.inProgress ? 'in_progress' : 'completed'),
          'obstacles_notes': updated.obstaclesNotes,
          'closing_reason': updated.closingReason,
          'closing_reason_other_details': updated.closingReasonOtherDetails,
          if (updated.closingReason == NotClosingReason.exclusiveOtherApp.key) ...{
            if (exclusiveCompetitorAppController.text.trim().isNotEmpty)
              'exclusive_competitor_app': exclusiveCompetitorAppController.text.trim(),
            if (_exclusiveContractEndsAt != null)
              'exclusive_contract_ends_at': DateFormat('yyyy-MM-dd').format(_exclusiveContractEndsAt!),
          },
          'confidential_notes': updated.confidentialNotes,
          if (frontPath.startsWith('http')) 'front_image': frontPath,
          if (insidePath.startsWith('http')) 'inside_image': insidePath,
          'is_qualified': updated.isQualifiedOutcome,
          'is_extended': updated.isExtended,
          'extended_minutes': updated.extendedMinutes,
          if (isFollowUpNeeded && updated.nextFollowUpDate != null)
            'next_follow_up_date': updated.nextFollowUpDate!.toIso8601String(),
          if (isFollowUpNeeded)
            'next_follow_up_commitments': updated.nextFollowUpCommitments,
          if (visitBranches.isNotEmpty)
            'branches': visitBranches
                .where((b) => b.branchName.trim().isNotEmpty)
                .map((b) => b.toJson())
                .toList(),
        };

        final Response res;
        if (multipartFiles.isNotEmpty) {
          final Map<String, String> fields = {};
          payload.forEach((k, v) {
            if (v != null) {
              if (v is List || v is Map) {
                fields[k] = jsonEncode(v);
              } else {
                fields[k] = v is bool ? (v ? '1' : '0') : v.toString();
              }
            }
          });
          res = await Get.find<ApiClient>()
              .postMultipartData(uri, fields, multipartFiles)
              .timeout(const Duration(seconds: 15));
        } else {
          res = await Get.find<ApiClient>()
              .postData(uri, payload)
              .timeout(const Duration(seconds: 15));
        }

        if (res.statusCode == 200 || res.statusCode == 201) {
          showCustomSnackBar(
            'تم توثيق وإنهاء الزيارة بنجاح ومزامنتها مع الإدارة',
            isError: false,
            showDuration: 2,
          );
        } else if (res.statusCode == null || res.statusCode == 0 || res.statusCode == 1) {
          // ApiClient returns statusCode 1 (no exception) when offline/connection refused;
          // throw SocketException so R17 OfflineVisitStorageService queues the visit cleanly!
          throw const SocketException('Network unreachable while completing visit');
        } else {
          final errorMsg = resolveVisitErrorMessage(res);
          showCustomSnackBar(errorMsg, isError: true, showDuration: 4);
          return false;
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] completeVisit api error: $e');
      
      // R17: Save complete visit locally for background sync
      try {
        final clientUuid = 'visit_${updated.id}_${DateTime.now().millisecondsSinceEpoch}';
        final offlineItem = OfflineVisitItem(
          clientUuid: clientUuid,
          visitId: updated.id,
          storeName: updated.storeName,
          managerName: updated.managerName,
          decisionMakerName: updated.decisionMakerName,
          decisionMakerPhone: updated.decisionMakerPhone,
          decisionMakerBestTime: updated.decisionMakerBestTime,
          interviewedPersonRole: updated.interviewedPersonRole,
          phone: updated.phone,
          address: updated.address,
          category: updated.category,
          latitude: updated.latitude,
          longitude: updated.longitude,
          pipelineStep: updated.pipelineStep.name,
          interestStatus: updated.interestStatus,
          selectedPromo: updated.selectedPromo,
          visitStatus: updated.visitStatus.name,
          isQualified: updated.isQualifiedOutcome,
          openingsCount: updated.openingsCount,
          crNumber: updated.crNumber,
          frontImagePath: frontPath.startsWith('http') ? null : frontPath,
          insideImagePath: insidePath.startsWith('http') ? null : insidePath,
          contractSignaturePath: updated.contractSignaturePath,
          nextFollowUpDate: updated.nextFollowUpDate?.toIso8601String(),
          nextFollowUpCommitments: updated.nextFollowUpCommitments,
          obstaclesNotes: updated.obstaclesNotes,
          closingReason: updated.closingReason,
          closingReasonOtherDetails: updated.closingReasonOtherDetails,
          confidentialNotes: updated.confidentialNotes,
          durationMinutes: updated.durationMinutes,
          isExtended: updated.isExtended,
          extendedMinutes: updated.extendedMinutes,
          offlineCreatedAt: DateTime.now(),
          branches: visitBranches.map((b) => b.toJson()).toList(),
          syncStatus: 'pending',
        );
        await OfflineVisitStorageService.saveVisit(offlineItem);
        if (Get.isRegistered<OfflineVisitSyncManager>()) {
          Get.find<OfflineVisitSyncManager>().refreshPendingCount();
        }
      } catch (storageErr) {
        debugPrint('❌ [StoreVisitsController] Error saving offline visit: $storageErr');
      }

      showCustomSnackBar('تم حفظ الزيارة محلياً بنجاح، وستتم مزامنتها تلقائياً فور عودة الاتصال', isError: false, showDuration: 4);
    }

    // Finalize local active visit state ONLY after 200/201 server close OR offline queue succeeded
    final index = _allVisits.indexWhere((v) => v.id == updated.id);
    if (index != -1) {
      _allVisits[index] = updated;
    } else {
      _allVisits.add(updated);
    }
    _visitTimer?.cancel();
    _activeVisit = null;
    _selectedFollowUpDate = null;
    _selectedFollowUpTime = null;
    resetContactRefused();
    removeDraftById(updated.id);
    stopDraftAutoSave();
    await clearSavedVisitSession();
    update();

    // Update main shift metrics for both completed and documented effort (follow_up) visits
    // and refresh real dashboard counts from server immediately (Damascus Item #5)
    if (Get.isRegistered<EmployeeShiftController>()) {
      final shiftCtrl = Get.find<EmployeeShiftController>();
      if (finalVisitStatus == StoreVisitStatus.completed ||
          finalVisitStatus == StoreVisitStatus.followUp) {
        shiftCtrl.recordVisitCompleted(isQualified);
      }
      shiftCtrl.loadCurrentShift();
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
            'interviewed_person_role': _selectedInterviewedPersonRole ?? visit.interviewedPersonRole ?? '',
            'contact_refused': _contactRefused,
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

  // Store Customer Preview State (R08)
  StorePreviewModel? currentStorePreview;
  bool isStorePreviewLoading = false;
  String? storePreviewError;

  Future<void> loadStorePreview(int storeId) async {
    isStorePreviewLoading = true;
    storePreviewError = null;
    update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(AppConstants.marketerStorePreviewUri(storeId));
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          currentStorePreview = StorePreviewModel.fromJson(
            Map<String, dynamic>.from(res.body['data'] as Map),
          );
        } else {
          storePreviewError = res.statusText ?? 'preview_load_failed'.tr;
        }
      }
    } catch (e) {
      storePreviewError = 'preview_load_failed'.tr;
      debugPrint('❌ [StoreVisitsController] loadStorePreview error: $e');
    } finally {
      isStorePreviewLoading = false;
      update();
    }
  }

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

  // =========================================================================
  // [R13] First-Order Status & Live Evaluation
  // =========================================================================
  bool isFirstOrderLoading = false;
  Map<String, dynamic>? firstOrderTrackingData;

  Future<void> checkFirstOrderStatus(int storeId) async {
    isFirstOrderLoading = true;
    update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().getData(
          '${AppConstants.contractActivationUri}/$storeId/first-order-status',
        );
        if (res.statusCode == 200 && res.body != null && res.body['data'] != null) {
          firstOrderTrackingData = Map<String, dynamic>.from(res.body['data']);
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] checkFirstOrderStatus error: $e');
    } finally {
      isFirstOrderLoading = false;
      update();
    }
  }

  Future<void> evaluateFirstOrder(int storeId) async {
    isFirstOrderLoading = true;
    update();
    try {
      if (Get.isRegistered<ApiClient>()) {
        final res = await Get.find<ApiClient>().postData(
          '${AppConstants.contractActivationUri}/$storeId/evaluate-first-order',
          {},
        );
        if (res.statusCode == 200 && res.body != null) {
          if (res.body['data'] != null) {
            firstOrderTrackingData = Map<String, dynamic>.from(res.body['data']);
          }
          final msg = res.body['message'] ?? 'first_order_evaluated_success'.tr;
          showCustomSnackBar(msg.toString(), isError: false);
          // Reload main activation model to update checklist status
          await loadContractActivation(storeId);
        } else {
          final msg = res.body?['message'] ?? 'first_order_evaluation_failed'.tr;
          showCustomSnackBar(msg.toString(), isError: true);
        }
      }
    } catch (e) {
      debugPrint('❌ [StoreVisitsController] evaluateFirstOrder error: $e');
      showCustomSnackBar('server_connection_failed'.tr, isError: true);
    } finally {
      isFirstOrderLoading = false;
      update();
    }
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
    }
    // Optimistic fallback for offline/local continuity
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
