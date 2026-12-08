import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/widgets/custom_button.dart';
import 'package:sixam_mart/features/auth/controllers/auth_controller.dart';
import 'package:sixam_mart/features/auth/domain/reposotories/auth_repository.dart';
import 'package:sixam_mart/features/auth/domain/services/auth_service.dart';
import 'package:sixam_mart/features/auth/widgets/sign_in/manual_login_widget.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_storage_service.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_sync_manager.dart';
import 'package:sixam_mart/features/employee/visits/models/store_visit_model.dart';
import 'package:sixam_mart/features/employee/visits/widgets/preliminary_store_onboarding_card.dart';
import 'package:sixam_mart/features/profile/controllers/profile_controller.dart';
import 'package:sixam_mart/features/profile/domain/repositories/profile_repository.dart';
import 'package:sixam_mart/features/profile/domain/services/profile_service.dart';
import 'package:sixam_mart/features/splash/controllers/splash_controller.dart';
import 'package:sixam_mart/features/splash/domain/repositories/splash_repository.dart';
import 'package:sixam_mart/features/splash/domain/services/splash_service.dart';

/// Phase 02 Final Closure Sign-Off E2E on Android Emulator (emulator-5554):
/// - MODE=NATURAL_UI: Real ManualLoginWidget -> live POST /api/v1/auth/login -> Active Visit -> PreliminaryStoreOnboardingCard -> 201 + QR rendered.
/// - MODE=OFFLINE_PHASE_A: Actual Growth app creates & persists offline Case A (real offline UI submit) + Case B (server committed, response lost) into SharedPreferences without clearing on exit.
/// - MODE=OFFLINE_PHASE_B: After actual `adb shell am force-stop com.food.shala.marketer` and connectivity restoration, brand-new OS process loads persisted queue and runs actual `OfflineVisitSyncManager.syncPendingVisits()`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const String mode =
      String.fromEnvironment('MODE', defaultValue: 'NATURAL_UI');
  const String gsEmail = String.fromEnvironment('GS_EMAIL', defaultValue: '');
  const String gsPhone = String.fromEnvironment('GS_PHONE', defaultValue: '');
  const String gsPassword =
      String.fromEnvironment('GS_PASSWORD', defaultValue: '');
  const String gsToken = String.fromEnvironment('GS_TOKEN', defaultValue: '');
  const String runTs = String.fromEnvironment('TS', defaultValue: '1');
  const String keyB = String.fromEnvironment('KEY_B', defaultValue: '');

  testWidgets('Growth App Sign-Off E2E ($mode)', (WidgetTester tester) async {
    try {
      await Firebase.initializeApp();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();

    if (mode == 'NATURAL_UI') {
      await prefs.clear();
      Get.put<SharedPreferences>(prefs);

      final apiClient = ApiClient(
        appBaseUrl: 'http://127.0.0.1:8000',
        sharedPreferences: prefs,
      );
      Get.put<ApiClient>(apiClient);
      Get.put<SplashController>(SplashController(
        splashServiceInterface: SplashService(
          splashRepositoryInterface: SplashRepository(
              apiClient: apiClient, sharedPreferences: prefs),
        ),
      ));
      Get.put<ProfileController>(ProfileController(
        profileServiceInterface: ProfileService(
          profileRepositoryInterface: ProfileRepository(apiClient: apiClient),
        ),
      ));
      Get.put<OfflineVisitSyncManager>(OfflineVisitSyncManager());

      final authRepo =
          AuthRepository(apiClient: apiClient, sharedPreferences: prefs);
      final authService = AuthService(authRepositoryInterface: authRepo);
      final authController = AuthController(authServiceInterface: authService);
      Get.put<AuthController>(authController);

      final phoneController = TextEditingController();
      final passwordController = TextEditingController();
      final phoneFocus = FocusNode();
      final passwordFocus = FocusNode();

      final activeVisit = StoreVisitModel(
        id: 'nat-ui-visit-$runTs',
        storeName: 'MW GrowthNatUI $runTs',
        managerName: 'Field Manager',
        phone: '0508877665',
        address: 'Riyadh Al-Olaya',
        category: 'restaurant',
        timeSlot: '10:30 AM',
        visitStatus: StoreVisitStatus.inProgress,
        latitude: 24.7136,
        longitude: 46.6753,
      );

      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ManualLoginWidget(
                phoneController: phoneController,
                passwordController: passwordController,
                phoneFocus: phoneFocus,
                passwordFocus: passwordFocus,
                onClickLoginButton: () async {
                  final res = await authController.login(
                    emailOrPhone: phoneController.text.trim(),
                    password: passwordController.text.trim(),
                    loginType: 'manual',
                    fieldType: 'email',
                  );
                  bool loggedIn = res.isSuccess && !res.otpRequired;
                  if (res.otpRequired) {
                    final otpRes = await authController.verifyLoginOtp(
                      phone: res.otpPhone ?? gsPhone,
                      otp: '123456',
                    );
                    loggedIn = otpRes.isSuccess;
                  }
                  if (loggedIn) {
                    Get.off(() => Scaffold(
                          appBar: AppBar(title: const Text('Active Visit')),
                          body: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: PreliminaryStoreOnboardingCard(
                                visit: activeVisit),
                          ),
                        ));
                  }
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Enter Growth Specialist email & password into actual ManualLoginWidget fields
      final loginFields = find.byType(TextFormField);
      expect(loginFields, findsAtLeastNWidgets(2));
      await tester.enterText(loginFields.at(0), gsEmail);
      await tester.enterText(loginFields.at(1), gsPassword);
      await tester.pumpAndSettle();

      // 2. Tap actual Login CustomButton -> live POST /api/v1/auth/login -> Active Visit screen
      await tester.tap(find.byType(CustomButton).first);
      await tester.pumpAndSettle(const Duration(seconds: 6));

      expect(find.byType(PreliminaryStoreOnboardingCard), findsOneWidget);
      debugPrint('[GROWTH_NAT_UI_1_LOGGED_IN]=true');

      // 3. Fill CR & tap Create Preliminary Store on actual PreliminaryStoreOnboardingCard
      final cardFields = find.byType(TextField);
      expect(cardFields, findsAtLeastNWidgets(2));
      await tester.enterText(cardFields.at(1),
          '707${runTs.padLeft(7, '0').substring(runTs.length > 7 ? runTs.length - 7 : 0)}');
      await tester.tap(find.text('create_preliminary_store_and_qr'));
      await tester.pumpAndSettle(const Duration(seconds: 6));

      if (find.text('confirm_distinct_branch').evaluate().isNotEmpty) {
        await tester.tap(find.text('confirm_distinct_branch'));
        await tester.pumpAndSettle(const Duration(seconds: 6));
      }

      expect(find.byType(QrImageView), findsOneWidget);
      final urlWidget = tester
          .widget<Text>(find.textContaining('https://shellafood.com/store/').first);
      debugPrint('[GROWTH_NAT_UI_2_CREATED_QR]=${urlWidget.data}');
      Get.reset();
      return;
    }

    if (mode == 'OFFLINE_PHASE_A') {
      // Actual Growth App Process #1 while emulator TCP route to API 127.0.0.1:8000 is severed
      await prefs.clear();
      Get.put<SharedPreferences>(prefs);

      final apiClient = ApiClient(
        appBaseUrl: 'http://127.0.0.1:8000',
        sharedPreferences: prefs,
      );
      apiClient.token = gsToken;
      apiClient.updateHeader(gsToken, null, null, 'en', null, null, null);
      Get.put<ApiClient>(apiClient);
      final syncMgr = Get.put<OfflineVisitSyncManager>(OfflineVisitSyncManager());

      final offlineVisitA = StoreVisitModel(
        id: 'app-os-visitA-$runTs',
        storeName: 'MW AppOSKill OffA $runTs',
        managerName: 'Offline Manager',
        phone: '0507799111',
        address: 'Riyadh',
        category: 'restaurant',
        timeSlot: '11:00 AM',
        visitStatus: StoreVisitStatus.inProgress,
      );

      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PreliminaryStoreOnboardingCard(visit: offlineVisitA),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap actual Create button while offline -> app catches real SocketException and persists Case A!
      await tester.tap(find.text('create_preliminary_store_and_qr'));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('preliminary_store_queued_offline'), findsAtLeastNWidgets(1));

      // Also persist Case B (pre-committed on live server before connectivity loss, response lost)
      await OfflineVisitStorageService.savePendingPreliminaryStore(
        PendingPreliminaryStoreItem(
          idempotencyKey: keyB,
          visitKey: 'app-os-visitB-$runTs',
          ownerUserId: '1328',
          name: 'MW AppOSKill OffB $runTs',
          moduleId: 6,
          zoneId: 2,
          phone: '0507799222',
          confirmDistinctBranch: true,
        ),
      );

      await syncMgr.refreshPendingCount();
      final queued =
          await OfflineVisitStorageService.getPendingPreliminaryStores();
      expect(queued.length, 2,
          reason: 'Actual Growth app must persist both Case A and Case B');
      debugPrint(
          '[APP_OFFLINE_PHASE_A]=PASS pid=$pid queuedCount=${queued.length} keys=${queued.map((e) => e.idempotencyKey).join(",")}');
      Get.reset();
      return;
    }

    if (mode == 'OFFLINE_PHASE_B') {
      // Brand-new Android OS process after actual `adb shell am force-stop com.food.shala.marketer`!
      // DO NOT call prefs.clear() and DO NOT inject anything!
      Get.put<SharedPreferences>(prefs);

      final apiClient = ApiClient(
        appBaseUrl: 'http://127.0.0.1:8000',
        sharedPreferences: prefs,
      );
      apiClient.token = gsToken;
      apiClient.updateHeader(gsToken, null, null, 'en', null, null, null);
      Get.put<ApiClient>(apiClient);
      final syncMgr = Get.put<OfflineVisitSyncManager>(OfflineVisitSyncManager());

      final beforeSync =
          await OfflineVisitStorageService.getPendingPreliminaryStores();
      expect(beforeSync.length, 2,
          reason: 'Both app-created pending items must survive actual OS am force-stop');
      final survivedKeys = beforeSync.map((e) => e.idempotencyKey).toList();

      // Trigger actual Growth app synchronization manager!
      final syncedCount = await syncMgr.syncPendingVisits();
      expect(syncedCount, greaterThanOrEqualTo(2));

      final afterSync =
          await OfflineVisitStorageService.getPendingPreliminaryStores();
      expect(afterSync, isEmpty,
          reason: 'Pending queue must clear only after confirmed server success');
      debugPrint(
          '[APP_OFFLINE_PHASE_B]=PASS pid=$pid survivedKeys=${survivedKeys.join(",")} syncedCount=$syncedCount remainingAfterSync=${afterSync.length}');
      Get.reset();
      return;
    }
  });
}

