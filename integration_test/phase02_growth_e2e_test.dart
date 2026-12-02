import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_storage_service.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_sync_manager.dart';
import 'package:sixam_mart/features/employee/visits/models/store_visit_model.dart';
import 'package:sixam_mart/features/employee/visits/services/preliminary_store_onboarding_service.dart';
import 'package:sixam_mart/features/employee/visits/widgets/preliminary_store_onboarding_card.dart';

/// Real on-device Android Emulator Integration Test for Growth Specialist App.
/// Connects to live local Laravel API via adb reverse (http://127.0.0.1:8000).
/// Pass --dart-define=GS_TOKEN=... --dart-define=VENDOR_PHONE=... --dart-define=TS=...
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const String gsToken = String.fromEnvironment('GS_TOKEN', defaultValue: '');
  const String vendorPhone =
      String.fromEnvironment('VENDOR_PHONE', defaultValue: '+2001090259522');
  const String runTs = String.fromEnvironment('TS', defaultValue: '1');

  testWidgets(
      'Growth App Live Emulator E2E: Preliminary Store UI, Duplicate 409, Distinct Branch, Claim Token & Offline Sync A/B/C',
      (WidgetTester tester) async {
    expect(gsToken.isNotEmpty, true, reason: 'GS_TOKEN dart-define required');

    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    Get.put<SharedPreferences>(prefs);

    final apiClient = ApiClient(
      appBaseUrl: 'http://127.0.0.1:8000',
      sharedPreferences: prefs,
    );
    apiClient.token = gsToken;
    apiClient.updateHeader(gsToken, null, null, 'en', null, null, null);
    Get.put<ApiClient>(apiClient);
    Get.put<OfflineVisitSyncManager>(OfflineVisitSyncManager());

    final String sharedCr = '706${runTs.padLeft(7, '0').substring(runTs.length > 7 ? runTs.length - 7 : 0)}';

    final visit = StoreVisitModel(
      id: 'emu-visit-$runTs',
      storeName: 'MW EmuGrowth Store $runTs',
      managerName: 'Test Manager',
      phone: vendorPhone,
      address: 'Riyadh Al-Olaya',
      category: 'restaurant',
      timeSlot: '10:00 AM',
      visitStatus: StoreVisitStatus.inProgress,
      latitude: 24.7136,
      longitude: 46.6753,
    );

    // 1. Pump actual PreliminaryStoreOnboardingCard on emulator-5554
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('Active Store Visit (Emulator E2E)')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: PreliminaryStoreOnboardingCard(visit: visit),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter CR number & tap Create Preliminary Store
    final textFields = find.byType(TextField);
    expect(textFields, findsAtLeastNWidgets(2));
    await tester.enterText(textFields.at(1), sharedCr);
    await tester.tap(find.text('create_preliminary_store_and_qr'));
    await tester.pumpAndSettle(const Duration(seconds: 6));

    // If phone matched an existing store (409 potential_duplicate_store), confirm distinct branch via real UI!
    if (find.text('confirm_distinct_branch').evaluate().isNotEmpty) {
      expect(find.text('potential_duplicates_found'), findsOneWidget);
      await tester.tap(find.text('confirm_distinct_branch'));
      await tester.pumpAndSettle(const Duration(seconds: 6));
    }

    // Verify persistent Store ID, canonical QrImageView, and canonical URL rendered on screen
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('https://shellafood.com/store/'), findsOneWidget);

    // Issue Merchant Claim Token via real UI button
    await tester.tap(find.text('issue_merchant_claim_token'));
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(find.textContaining('CLM_'), findsOneWidget);

    // Extract created claim token & URL text for logs
    final urlWidget = tester.widget<Text>(find.textContaining('https://shellafood.com/store/').first);
    final claimWidget = tester.widget<Text>(find.textContaining('CLM_').first);
    debugPrint('[GROWTH_EMU_E2E_URL]=${urlWidget.data}');
    debugPrint('[GROWTH_EMU_E2E_CLAIM]=${claimWidget.data}');

    // 2. Duplicate 409 conflict & distinct branch confirmation via real UI on a second visit with same CR
    final dupVisit = StoreVisitModel(
      id: 'emu-visit-dup-$runTs',
      storeName: 'MW EmuGrowth Branch2 $runTs',
      managerName: 'Test Manager',
      phone: vendorPhone,
      address: 'Riyadh Al-Malqa',
      category: 'restaurant',
      timeSlot: '11:00 AM',
      visitStatus: StoreVisitStatus.inProgress,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: PreliminaryStoreOnboardingCard(
              key: ValueKey('dup-visit-$runTs'),
              visit: dupVisit,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), sharedCr);
    await tester.tap(find.text('create_preliminary_store_and_qr'));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    // Verify 409 duplicate conflict UI appears with Reuse & Confirm Distinct Branch
    expect(find.text('potential_duplicates_found'), findsOneWidget);
    expect(find.text('confirm_distinct_branch'), findsOneWidget);

    // Confirm legitimate distinct branch -> receives its own distinct canonical QR!
    await tester.tap(find.text('confirm_distinct_branch'));
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.byType(QrImageView), findsOneWidget);
    final branch2UrlWidget = tester.widget<Text>(find.textContaining('https://shellafood.com/store/').first);
    expect(branch2UrlWidget.data, isNot(equals(urlWidget.data)));
    debugPrint('[GROWTH_EMU_E2E_BRANCH2_URL]=${branch2UrlWidget.data}');

    // 3. Offline Sync Scenario A (request never reaches server -> persisted -> relaunch -> auto sync)
    final offlineKeyA = await OfflineVisitStorageService.getOrCreatePreliminaryIdempotencyKey('emu-offA-$runTs');
    await OfflineVisitStorageService.savePendingPreliminaryStore(
      PendingPreliminaryStoreItem(
        idempotencyKey: offlineKeyA,
        visitKey: 'emu-offA-$runTs',
        ownerUserId: '1328',
        name: 'MW EmuOfflineA $runTs',
        moduleId: 6,
        zoneId: 2,
        phone: '0507711223',
        confirmDistinctBranch: true,
      ),
    );
    // Simulate app process restart by disposing GetX controller & re-initializing from real Android SharedPreferences
    Get.delete<OfflineVisitSyncManager>();
    final freshSyncMgr = Get.put<OfflineVisitSyncManager>(OfflineVisitSyncManager());
    await freshSyncMgr.refreshPendingCount();
    expect(freshSyncMgr.pendingCount.value, greaterThanOrEqualTo(1));

    // Connectivity restored -> syncPendingVisits replays persisted item
    final syncedA = await freshSyncMgr.syncPendingVisits();
    expect(syncedA, greaterThanOrEqualTo(1));
    final remainingA = await OfflineVisitStorageService.getPendingPreliminaryStores(ownerUserId: '1328');
    expect(remainingA, isEmpty);
    debugPrint('[GROWTH_EMU_OFFLINE_A]=PASS');

    // 4. Offline Sync Scenario B (server commits, response lost -> persisted -> replay same idempotency_key -> idempotent_replay=true)
    const offlineKeyB = 'emu-offB-$runTs';
    final svc = PreliminaryStoreOnboardingService(apiClient: apiClient);
    final committed = await svc.createPreliminaryStore(
      name: 'MW EmuOfflineB $runTs',
      moduleId: 6,
      zoneId: 2,
      phone: '0507711224',
      idempotencyKey: offlineKeyB,
      confirmDistinctBranch: true,
    );
    expect(committed?.storeId, isNotNull);
    // Client lost response & persisted the exact same key
    await OfflineVisitStorageService.savePendingPreliminaryStore(
      PendingPreliminaryStoreItem(
        idempotencyKey: offlineKeyB,
        visitKey: 'emu-offB-$runTs',
        ownerUserId: '1328',
        name: 'MW EmuOfflineB $runTs',
        moduleId: 6,
        zoneId: 2,
        phone: '0507711224',
        confirmDistinctBranch: true,
      ),
    );
    // Replay returns EXACT same storeId & canonical QR without creating duplicate!
    final replayed = await svc.createPreliminaryStore(
      name: 'MW EmuOfflineB $runTs',
      moduleId: 6,
      zoneId: 2,
      phone: '0507711224',
      idempotencyKey: offlineKeyB,
      confirmDistinctBranch: true,
    );
    expect(replayed?.idempotentReplay, true);
    expect(replayed?.storeId, committed?.storeId);
    expect(replayed?.unifiedQr?.token, committed?.unifiedQr?.token);
    await OfflineVisitStorageService.removePendingPreliminaryStore(offlineKeyB);
    debugPrint('[GROWTH_EMU_OFFLINE_B]=PASS storeId=${committed?.storeId}');

    // 5. Offline Sync Scenario C (Account Isolation: GS A queues -> GS B sees 0 -> GS A still owns it)
    await OfflineVisitStorageService.savePendingPreliminaryStore(
      PendingPreliminaryStoreItem(
        idempotencyKey: 'emu-offC-$runTs',
        visitKey: 'emu-offC-$runTs',
        ownerUserId: '1328',
        name: 'MW EmuOfflineC $runTs',
        moduleId: 6,
        zoneId: 2,
        confirmDistinctBranch: true,
      ),
    );
    final gsBQueue = await OfflineVisitStorageService.getPendingPreliminaryStores(ownerUserId: '9999');
    expect(gsBQueue, isEmpty);
    final gsAQueue = await OfflineVisitStorageService.getPendingPreliminaryStores(ownerUserId: '1328');
    expect(gsAQueue.length, 1);
    await OfflineVisitStorageService.removePendingPreliminaryStore('emu-offC-$runTs');
    debugPrint('[GROWTH_EMU_OFFLINE_C]=PASS');

    Get.reset();
  });
}
