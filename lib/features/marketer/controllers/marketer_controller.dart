import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/features/auth/domain/reposotories/auth_repository_interface.dart';
import 'package:sixam_mart/util/app_constants.dart';
import 'package:sixam_mart/util/environment_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/features/auth/helper/qr_referral_token_storage.dart';

///   Controller for the in-app "Coupon Marketer" feature.
///   Talks to the backend endpoints:
///   GET  /api/v1/customer/marketer/dashboard
///   POST /api/v1/customer/marketer/apply
class MarketerController extends GetxController implements GetxService {
  final ApiClient apiClient;
  MarketerController({required this.apiClient});

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isSubmitting = false;
  bool get isSubmitting => _isSubmitting;

  bool _isLoadingWithdrawals = false;
  bool get isLoadingWithdrawals => _isLoadingWithdrawals;

  bool _withdrawalsError = false;
  bool get withdrawalsError => _withdrawalsError;

  List<Map<String, dynamic>> _withdrawals = [];
  List<Map<String, dynamic>> get withdrawals => _withdrawals;

  Map<String, dynamic>? _data;
  Map<String, dynamic>? get data => _data;

  static const String _cacheKey = 'marketer_dashboard_cached_data';

  @override
  void onInit() {
    super.onInit();
    _loadFromCache();
  }

  void _loadFromCache() {
    try {
      if (Get.isRegistered<SharedPreferences>()) {
        final sp = Get.find<SharedPreferences>();
        final cached = sp.getString(_cacheKey);
        if (cached != null && cached.isNotEmpty) {
          _data = Map<String, dynamic>.from(jsonDecode(cached));
        }
      }
    } catch (e) {
      debugPrint('⚠️ [MarketerController] Error loading cache: $e');
    }
  }

  void _saveToCache(Map<String, dynamic> data) {
    try {
      if (Get.isRegistered<SharedPreferences>()) {
        Get.find<SharedPreferences>().setString(_cacheKey, jsonEncode(data));
      }
    } catch (e) {
      debugPrint('⚠️ [MarketerController] Error saving cache: $e');
    }
  }

  Timer? _pendingPollingTimer;

  void reset() {
    _stopPendingPolling();
    _data = null;
    _withdrawals = [];
    _withdrawalsError = false;
    _isLoadingWithdrawals = false;
    _isLoading = false;
    _isSubmitting = false;
    try {
      if (Get.isRegistered<SharedPreferences>()) {
        Get.find<SharedPreferences>().remove(_cacheKey);
      }
    } catch (e) {
      debugPrint('⚠️ [MarketerController] Error clearing cache: $e');
    }
    update();
  }

  /// none | pending | approved | rejected | suspended
  String get status => (_data?['marketer_status'] ?? 'none').toString();
  String get marketerType => (_data?['marketer_type'] ?? '').toString();
  bool get isGrowthSpecialist => marketerType == 'growth_specialist';
  bool get isFreelance => marketerType == 'freelance' || (!isGrowthSpecialist && status == 'approved');
  bool get isRejectedSpecialistOfferedFreelance => _data?['rejected_as_specialist_offered_freelance'] == true;

  String get code => (_data?['code'] ?? '').toString();
  String get qrLink => (_data?['qr_link'] ?? '${EnvironmentConfig.baseUrl}/join?ref=$code').toString();
  String get appDeepLink => (_data?['app_deep_link'] ?? 'shella://join?ref=$code').toString();
  String get shareText => (_data?['share_text'] ?? 'حمّل تطبيق شلة واستخدم كودي $code واحصل على مكافأة! $qrLink').toString();

  double get balance => double.tryParse('${_data?['balance'] ?? 0}') ?? 0.0;
  double get lifetimeEarnings => double.tryParse('${_data?['lifetime_earnings'] ?? _data?['total_earned'] ?? 0}') ?? 0.0;
  double get pendingBalance => double.tryParse('${_data?['pending_balance'] ?? 0}') ?? 0.0;
  int get pendingDays => int.tryParse('${_data?['pending_days'] ?? 0}') ?? 0;
  double get minTransferAmount => double.tryParse('${_data?['min_transfer_amount'] ?? 200}') ?? 200.0;
  double get commissionRate => double.tryParse('${_data?['commission_rate'] ?? 1.0}') ?? 1.0;

  int get todayReferred => int.tryParse('${_data?['today_referred'] ?? 0}') ?? 0;
  int get acquiredCustomers => int.tryParse('${_data?['acquired_customers'] ?? _data?['today_referred'] ?? 0}') ?? 0;
  int get registeredCustomers => int.tryParse('${_data?['registered_customers'] ?? _data?['acquired_customers'] ?? 0}') ?? 0;
  int get payingCustomers => int.tryParse('${_data?['paying_customers'] ?? 0}') ?? 0;
  int get totalScans => int.tryParse('${_data?['total_scans'] ?? 0}') ?? 0;
  int get joinedMarketersCount => int.tryParse('${_data?['joined_marketers_count'] ?? _data?['sub_marketers_count'] ?? 0}') ?? 0;
  int get hesitantCustomers => int.tryParse('${_data?['hesitant_customers'] ?? 0}') ?? 0;
  int get kpiGrowthPct => int.tryParse('${_data?['kpi_growth_pct'] ?? 12}') ?? 12;

  // Freelance wallet earnings cards (Figma 10055:44761)
  double get directEarnings => double.tryParse('${_data?['direct_earnings'] ?? 0}') ?? 0.0;
  int get directCustomersCount => int.tryParse('${_data?['direct_customers_count'] ?? 0}') ?? 0;
  double get directRate => double.tryParse('${_data?['direct_marketers_rate'] ?? 0.5}') ?? 0.5;
  double get teamEarnings => double.tryParse('${_data?['team_earnings'] ?? 0}') ?? 0.0;
  int get teamCustomersCount => int.tryParse('${_data?['team_customers_count'] ?? 0}') ?? 0;
  double get teamRate => double.tryParse('${_data?['team_customers_rate'] ?? 0.25}') ?? 0.25;
  List<Map<String, dynamic>> get recentCommissions => ((_data?['recent_commissions'] as List?) ?? [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  String get appliedAt {
    final raw = (_data?['applied_at'] ?? '').toString();
    if (raw.isNotEmpty) {
      try {
        final dt = DateTime.parse(raw);
        const arabicMonths = [
          'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
          'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
        ];
        return '${dt.day} ${arabicMonths[dt.month - 1]} ${dt.year}';
      } catch (_) {
        return raw;
      }
    }
    final now = DateTime.now();
    const arabicMonths = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
    ];
    return '${now.day} ${arabicMonths[now.month - 1]} ${now.year}';
  }

  List<dynamic> get transactions => (_data?['transactions'] as List?) ?? [];
  Map<String, dynamic> get funnel => (_data?['funnel'] is Map) ? Map<String, dynamic>.from(_data!['funnel']) : {};

  Future<void> loadDashboard({bool notify = true}) async {
    _isLoading = true;
    if (notify) update();
    try {
      // useEtag: false → always forces a fresh 200 response (avoids 304 with null body)
      final Response response = await apiClient.getData(
        '/api/v1/customer/marketer/dashboard',
        useEtag: false,
      );
      debugPrint('🔍 [MarketerController] status=${response.statusCode}, body=${response.body}');
      if (response.statusCode == 200 && response.body != null) {
        _data = Map<String, dynamic>.from(
            response.body['data'] ?? <String, dynamic>{'marketer_status': 'none'});
        if (_data != null) {
          _saveToCache(_data!);
        }
        if (status == 'pending') {
          _startPendingPolling();
        } else {
          _stopPendingPolling();
        }
      } else {
        _data ??= {'marketer_status': 'none'};
      }
    } catch (e) {
      debugPrint('❌ [MarketerController] load error: $e');
      _data ??= {'marketer_status': 'none'};
    }
    _isLoading = false;
    update();
  }

  void _startPendingPolling() {
    if (_pendingPollingTimer != null && _pendingPollingTimer!.isActive) return;
    _pendingPollingTimer = Timer.periodic(const Duration(seconds: 20), (timer) {
      if (status == 'pending') {
        loadDashboard(notify: true);
      } else {
        _stopPendingPolling();
      }
    });
  }

  void _stopPendingPolling() {
    _pendingPollingTimer?.cancel();
    _pendingPollingTimer = null;
  }

  Future<bool> acceptFreelanceOffer() async {
    try {
      _isLoading = true;
      update();
      await apiClient.postData('/api/v1/customer/marketer/accept-freelance-offer', {});
    } catch (e) {
      debugPrint("Error accepting freelance offer: ");
    }
    if (_data != null) {
      _data!['rejected_as_specialist_offered_freelance'] = false;
    }
    _isLoading = false;
    update();
    return true;
  }

  @override
  void onClose() {
    _stopPendingPolling();
    super.onClose();
  }

  Future<bool> apply({
    required String firstName,
    required String lastName,
    required String phone,
    required String profession,
    String? documentType,
    XFile? documentFile,
    String? idNumber,
    String? notes,
    String? supervisorCode,
    String? marketerType,
  }) async {
    _isSubmitting = true;
    update();
    bool ok = false;
    try {
      // Auto-extract supervisor / referral code from QR / deep link storage in the background
      String? storedRefToken;
      if (Get.isRegistered<SharedPreferences>()) {
        storedRefToken = QrReferralTokenStorage(Get.find<SharedPreferences>()).getStoredToken();
      }
      final String? finalSupervisorCode = (supervisorCode != null && supervisorCode.trim().isNotEmpty)
          ? supervisorCode.trim()
          : storedRefToken;

      final Map<String, String> body = {
        'first_name': firstName,
        'last_name': lastName,
        'phone': phone,
        'profession': profession,
        if (documentType != null && documentType.isNotEmpty) 'document_type': documentType,
        'id_number': idNumber ?? phone,
        'notes': notes ?? '',
        if (finalSupervisorCode != null && finalSupervisorCode.isNotEmpty) 'supervisor_code': finalSupervisorCode,
        if (finalSupervisorCode != null && finalSupervisorCode.isNotEmpty) 'referral_code': finalSupervisorCode,
        if (marketerType != null && marketerType.isNotEmpty) 'marketer_type': marketerType,
      };

      Response response;
      if (documentFile != null) {
        response = await apiClient.postMultipartData(
          '/api/v1/customer/marketer/apply',
          body,
          [MultipartBody('id_image', documentFile)],
          handleError: false,
        );
      } else {
        response = await apiClient.postData(
          '/api/v1/customer/marketer/apply',
          body,
          handleError: false,
        );
      }

      debugPrint('🔍 [MarketerController] apply response: statusCode=${response.statusCode}, body=${response.body}, statusText=${response.statusText}');
      if (response.statusCode == 200) {
        ok = true;
        if (Get.isRegistered<SharedPreferences>()) {
          await QrReferralTokenStorage(Get.find<SharedPreferences>()).clearToken();
        }
        if (response.body != null && response.body is Map) {
          final resData = response.body as Map<String, dynamic>;
          final dynamic token = resData['token'];
          if (token != null && token.toString().isNotEmpty) {
            if (Get.isRegistered<AuthRepositoryInterface>()) {
              await Get.find<AuthRepositoryInterface>().saveUserToken(token.toString());
            }
          }
          if (resData['data'] != null && resData['data'] is Map) {
            _data = Map<String, dynamic>.from(resData['data'] as Map);
          }
        }
        await loadDashboard();
      } else {
        String? errorMsg;
        if (response.body is Map) {
          final resData = response.body as Map;
          errorMsg = resData['message']?.toString() ?? resData['error']?.toString();
        }
        Get.snackbar(
          'warning'.tr,
          (errorMsg != null && errorMsg.isNotEmpty) ? errorMsg : 'failed_to_send_application'.tr,
          backgroundColor: Colors.redAccent,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      debugPrint('Marketer apply error: $e');
    }
    _isSubmitting = false;
    update();
    return ok;
  }

  /// Fetch real withdrawal settings, saved bank info, and withdrawal history
  Future<Map<String, dynamic>?> loadWithdrawals() async {
    _isLoadingWithdrawals = true;
    _withdrawalsError = false;
    update();
    try {
      final response = await apiClient.getData(
        AppConstants.marketerWithdrawalsUri,
        handleError: false,
      );
      if (response.statusCode == 200 && response.body is Map && response.body['data'] is Map) {
        final data = Map<String, dynamic>.from(response.body['data'] as Map);
        final rawList = data['withdrawals'];
        if (rawList is List) {
          _withdrawals = rawList
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        } else {
          _withdrawals = [];
        }
        _isLoadingWithdrawals = false;
        update();
        return data;
      }
      _withdrawalsError = true;
    } catch (e) {
      _withdrawalsError = true;
      debugPrint('❌ [MarketerController] loadWithdrawals error: $e');
    }
    _isLoadingWithdrawals = false;
    update();
    return null;
  }

  /// Submit a real bank withdrawal request to POST /api/v1/customer/marketer/withdraw
  Future<({bool ok, String message})> submitWithdrawal({
    required double amount,
    required String bankName,
    required String beneficiaryName,
    required String iban,
  }) async {
    _isSubmitting = true;
    update();
    try {
      final normalizedIban = iban.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      final finalIban = normalizedIban.startsWith('SA') ? normalizedIban : 'SA$normalizedIban';
      final response = await apiClient.postData(
        AppConstants.marketerWithdrawUri,
        {
          'amount': amount,
          'bank_name': bankName.trim(),
          'beneficiary_name': beneficiaryName.trim(),
          'iban': finalIban,
        },
        handleError: false,
      );

      final body = response.body is Map ? Map<String, dynamic>.from(response.body as Map) : <String, dynamic>{};
      final message = body['message']?.toString() ?? '';

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (body['data'] is Map) {
          final resData = Map<String, dynamic>.from(body['data'] as Map);
          if (_data != null) {
            if (resData['withdrawable_balance'] != null) {
              _data!['balance'] = resData['withdrawable_balance'];
              _data!['withdrawable_balance'] = resData['withdrawable_balance'];
            }
            if (resData['reserved_balance'] != null) {
              _data!['reserved_balance'] = resData['reserved_balance'];
            }
            _saveToCache(_data!);
          }
        }
        await loadDashboard();
        _isSubmitting = false;
        update();
        return (
          ok: true,
          message: message.isNotEmpty ? message : 'transfer_request_sent_success'.tr,
        );
      }

      _isSubmitting = false;
      update();
      return (
        ok: false,
        message: message.isNotEmpty ? message : 'something_went_wrong'.tr,
      );
    } catch (e) {
      debugPrint('❌ [MarketerController] submitWithdrawal error: $e');
      _isSubmitting = false;
      update();
      return (ok: false, message: 'something_went_wrong'.tr);
    }
  }

  Map<String, dynamic>? _smartMenuCommissions;
  Map<String, dynamic>? get smartMenuCommissions => _smartMenuCommissions;

  double get smartMenuAvailableBalance =>
      double.tryParse('${_smartMenuCommissions?['summary']?['available_balance'] ?? 0}') ?? 0.0;
  bool get canWithdrawSmartMenuCommissions =>
      _smartMenuCommissions?['summary']?['can_withdraw'] == true;

  Future<void> loadSmartMenuCommissions() async {
    try {
      final res = await apiClient.getData('/api/v1/customer/marketer/smart-menu-commissions');
      if (res.statusCode == 200 && res.body is Map && res.body['data'] is Map) {
        _smartMenuCommissions = Map<String, dynamic>.from(res.body['data'] as Map);
        update();
      }
    } catch (e) {
      debugPrint('⚠️ [MarketerController] loadSmartMenuCommissions error: $e');
    }
  }

  Future<({bool ok, String message})> requestSmartMenuWithdrawal({
    required double amount,
    String? iban,
    String? bankName,
    String? accountHolder,
  }) async {
    if (amount < 200.0) {
      return (ok: false, message: 'الحد الأدنى للسحب هو 200 ريال');
    }
    try {
      final res = await apiClient.postData('/api/v1/customer/marketer/smart-menu-commissions/withdraw', {
        'amount': amount,
        if (iban != null && iban.isNotEmpty) 'iban': iban,
        if (bankName != null && bankName.isNotEmpty) 'bank_name': bankName,
        if (accountHolder != null && accountHolder.isNotEmpty) 'account_holder': accountHolder,
      });
      if (res.statusCode == 201 || res.statusCode == 200) {
        await loadSmartMenuCommissions();
        return (ok: true, message: 'تم تقديم طلب سحب العمولات بنجاح');
      }
      final msg = (res.body is Map ? res.body['message']?.toString() : null) ?? 'something_went_wrong'.tr;
      return (ok: false, message: msg);
    } catch (e) {
      return (ok: false, message: 'something_went_wrong'.tr);
    }
  }
}
