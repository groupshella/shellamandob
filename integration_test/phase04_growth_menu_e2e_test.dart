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
  const String stage = String.fromEnvironment('STAGE', defaultValue: 'submit_r1');

  testWidgets('Phase 04 Growth Smart Menu Review Submission & Correction E2E', (WidgetTester tester) async {
    expect(gsEmail.isNotEmpty, true, reason: 'GS_EMAIL required');
    expect(gsPassword.isNotEmpty, true, reason: 'GS_PASSWORD required');
    final int storeId = int.parse(storeIdStr);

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
                  Get.off(() => GrowthSmartMenuScreen(storeId: storeId, storeName: 'P4 Integrated Store'));
                }
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final loginFields = find.byType(TextFormField);
    await tester.enterText(loginFields.at(0), gsEmail);
    await tester.enterText(loginFields.at(1), gsPassword);
    await tester.pumpAndSettle();

    final loginBtn = find.byType(CustomButton).first;
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pumpAndSettle(const Duration(seconds: 6));
    expect(find.byType(GrowthSmartMenuScreen), findsOneWidget);

    final service = GrowthSmartMenuService(apiClient: apiClient);

    if (stage == 'submit_r1') {
      final secRes = await service.createSection(storeId, name: 'P4_Int_Burgers', nameEn: 'P4 Int Burgers');
      expect(secRes.statusCode, 201);
      final secId = secRes.body['data']['id'];
      final itemRes = await service.createItem(storeId, {
        'section_id': secId,
        'name': 'P4_Int_Burger',
        'name_en': 'P4 Int Burger',
        'price': 35,
        'allow_customer_notes': true,
      });
      expect(itemRes.statusCode, 201);

      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle(const Duration(seconds: 4));

      await tester.tap(find.text('smart_menu_submit_review'.tr));
      await tester.pumpAndSettle(const Duration(seconds: 4));

      final revRes = await service.listRevisions(storeId);
      expect(revRes.statusCode, 200);
      final r1 = (revRes.body['data']['revisions'] as List).first;
      final r1Id = r1['id'];
      expect(r1['status'], 'under_review');

      // Growth Specialist cannot approve or publish
      final unauthApprove = await apiClient.postData(
        '/api/v1/customer/marketer/stores/$storeId/smart-menu/revisions/$r1Id/approve',
        {},
        handleError: false,
      );
      expect(unauthApprove.statusCode, 403);
      final unauthPublish = await apiClient.postData(
        '/api/v1/customer/marketer/stores/$storeId/smart-menu/revisions/$r1Id/publish',
        {},
        handleError: false,
      );
      expect(unauthPublish.statusCode, 403);

      debugPrint('[GROWTH_P4_STAGE_SUBMIT_R1_PASSED]=true storeId=$storeId r1Id=$r1Id');
    } else if (stage == 'resubmit_r2') {
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle(const Duration(seconds: 4));

      final revRes = await service.listRevisions(storeId);
      final r1 = (revRes.body['data']['revisions'] as List).first;
      expect(r1['status'], 'changes_requested');
      expect((r1['review_feedback'] ?? '').toString().isNotEmpty, true);

      final ov = await service.getOverview(storeId);
      final item = (ov.body['data']['sections'] as List).first['items'].first;
      await service.updateItem(storeId, item['id'], {'price': 30});

      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle(const Duration(seconds: 4));
      await tester.tap(find.text('smart_menu_submit_review'.tr));
      await tester.pumpAndSettle(const Duration(seconds: 4));

      final revRes2 = await service.listRevisions(storeId);
      final r2 = (revRes2.body['data']['revisions'] as List).first;
      expect(r2['revision_number'], 2);
      expect(r2['status'], 'under_review');

      debugPrint('[GROWTH_P4_STAGE_RESUBMIT_R2_PASSED]=true storeId=$storeId r2Id=${r2['id']}');
    } else if (stage == 'verify_published') {
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle(const Duration(seconds: 4));
      final lc = await service.getLifecycle(storeId);
      expect(lc.statusCode, 200);
      expect(lc.body['data']['has_published_menu'], true);
      debugPrint('[GROWTH_P4_STAGE_PUBLISHED_PASSED]=true storeId=$storeId pubRev=${lc.body['data']['published_revision']?['revision_number']}');
    }

    Get.reset();
  });
}
