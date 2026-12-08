import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/widgets/custom_button.dart';
import 'package:sixam_mart/features/auth/controllers/auth_controller.dart';
import 'package:sixam_mart/features/auth/domain/reposotories/auth_repository.dart';
import 'package:sixam_mart/features/auth/domain/services/auth_service.dart';
import 'package:sixam_mart/features/auth/widgets/sign_in/manual_login_widget.dart';
import 'package:sixam_mart/features/employee/visits/screens/growth_smart_menu_screen.dart';
import 'package:sixam_mart/features/employee/visits/services/growth_smart_menu_service.dart';
import 'package:sixam_mart/features/profile/controllers/profile_controller.dart';
import 'package:sixam_mart/features/profile/domain/repositories/profile_repository.dart';
import 'package:sixam_mart/features/profile/domain/services/profile_service.dart';
import 'package:sixam_mart/features/splash/controllers/splash_controller.dart';
import 'package:sixam_mart/features/splash/domain/repositories/splash_repository.dart';
import 'package:sixam_mart/features/splash/domain/services/splash_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const String gsEmail = String.fromEnvironment('GS_EMAIL', defaultValue: '');
  const String gsPhone = String.fromEnvironment('GS_PHONE', defaultValue: '');
  const String gsPassword = String.fromEnvironment('GS_PASSWORD', defaultValue: '');
  const String storeIdStr = String.fromEnvironment('STORE_ID', defaultValue: '0');
  const String unauthStoreIdStr = String.fromEnvironment('UNAUTH_STORE_ID', defaultValue: '0');
  const String expectedUpdatedItem = String.fromEnvironment('EXPECTED_UPDATED_ITEM', defaultValue: '');

  testWidgets('Phase 03 Growth Specialist Smart Menu Natural UI + Cross-App E2E', (WidgetTester tester) async {
    expect(gsEmail.isNotEmpty, true, reason: 'GS_EMAIL required');
    expect(gsPassword.isNotEmpty, true, reason: 'GS_PASSWORD required');
    final int storeId = int.parse(storeIdStr);
    final int unauthStoreId = int.parse(unauthStoreIdStr);

    try {
      await Firebase.initializeApp();
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    Get.put<SharedPreferences>(prefs);

    final apiClient = ApiClient(appBaseUrl: 'http://127.0.0.1:8000', sharedPreferences: prefs);
    Get.put<ApiClient>(apiClient);

    Get.put<SplashController>(SplashController(
      splashServiceInterface: SplashService(
        splashRepositoryInterface: SplashRepository(apiClient: apiClient, sharedPreferences: prefs),
      ),
    ));
    Get.put<ProfileController>(ProfileController(
      profileServiceInterface: ProfileService(
        profileRepositoryInterface: ProfileRepository(apiClient: apiClient),
      ),
    ));
    final authController = AuthController(
      authServiceInterface: AuthService(
        authRepositoryInterface: AuthRepository(apiClient: apiClient, sharedPreferences: prefs),
      ),
    );
    Get.put<AuthController>(authController);

    final phoneController = TextEditingController();
    final passwordController = TextEditingController();
    final phoneFocus = FocusNode();
    final passwordFocus = FocusNode();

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
                  Get.off(() => GrowthSmartMenuScreen(storeId: storeId, storeName: 'MW P3 Store'));
                }
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Natural login via ManualLoginWidget
    final loginFields = find.byType(TextFormField);
    expect(loginFields, findsAtLeastNWidgets(2));
    await tester.enterText(loginFields.at(0), gsEmail);
    await tester.enterText(loginFields.at(1), gsPassword);
    await tester.pumpAndSettle();

    final loginBtn = find.byType(CustomButton).first;
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pumpAndSettle(const Duration(seconds: 6));

    expect(find.byType(GrowthSmartMenuScreen), findsOneWidget);

    // 2. If EXPECTED_UPDATED_ITEM is set, tap real Refresh button and verify Web Portal edit!
    if (expectedUpdatedItem.isNotEmpty) {
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.textContaining(expectedUpdatedItem), findsWidgets);
      debugPrint('[GROWTH_CROSS_APP_REFRESH_PASSED]=true expected=$expectedUpdatedItem');
      Get.reset();
      return;
    }

    // Create Section + Proposed Product via GrowthSmartMenuService & tap real UI Refresh button
    final service = GrowthSmartMenuService(apiClient: apiClient);
    final secRes = await service.createSection(storeId, name: 'GS_E2E_Section', nameEn: 'GS E2E Section');
    expect(secRes.statusCode == 201 && secRes.body['data']?['id'] != null, true);

    final itemRes = await service.createItem(storeId, {
      'section_id': secRes.body['data']['id'],
      'name': 'GS_E2E_Pizza',
      'name_en': 'GS E2E Pizza',
      'price': 45,
      'allow_customer_notes': true,
    });
    expect(itemRes.statusCode == 201 && itemRes.body['data']?['id'] != null, true);

    // Tap production UI refresh button (no UniqueKey or preventDuplicates workaround)
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.textContaining('GS_E2E_Section'), findsWidgets);
    expect(find.textContaining('GS_E2E_Pizza'), findsWidgets);

    // 3. Unauthorized store must fail with 403 / non-200
    if (unauthStoreId > 0) {
      final deniedRes = await service.getOverview(unauthStoreId);
      expect(deniedRes.statusCode, 403, reason: 'Unauthorized store must be denied for Growth Specialist');
    }

    debugPrint('[GROWTH_PHASE03_E2E_PASSED]=true storeId=$storeId unauthStoreId=$unauthStoreId');
    Get.reset();
  });
}
