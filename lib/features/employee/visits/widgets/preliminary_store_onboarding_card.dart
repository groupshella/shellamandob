import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_storage_service.dart';
import 'package:sixam_mart/features/employee/services/offline_visit_sync_manager.dart';
import '../models/preliminary_store_qr_model.dart';
import '../models/store_visit_model.dart';
import '../screens/growth_smart_menu_screen.dart';
import '../services/preliminary_store_onboarding_service.dart';

class PreliminaryStoreOnboardingCard extends StatefulWidget {
  final StoreVisitModel visit;
  const PreliminaryStoreOnboardingCard({super.key, required this.visit});

  @override
  State<PreliminaryStoreOnboardingCard> createState() =>
      _PreliminaryStoreOnboardingCardState();
}

class _PreliminaryStoreOnboardingCardState
    extends State<PreliminaryStoreOnboardingCard> {
  final TextEditingController _crController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  PreliminaryStoreQrModel? _qrModel;
  List<Map<String, dynamic>> _duplicates = <Map<String, dynamic>>[];
  String? _issuedClaimToken;
  String? _errorMessage;
  bool _isBusy = false;
  bool _isQueuedOffline = false;
  final int _selectedModuleId = 6;
  final int _selectedZoneId = 2;

  @override
  void initState() {
    super.initState();
    _phoneController.text = widget.visit.phone;
    _checkExistingOfflineQueue();
  }

  @override
  void dispose() {
    _crController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String get _visitKey =>
      widget.visit.id.isNotEmpty ? widget.visit.id : widget.visit.storeName;

  Future<void> _checkExistingOfflineQueue() async {
    final pending =
        await OfflineVisitStorageService.getPendingPreliminaryStores();
    if (!mounted) return;
    setState(() {
      _isQueuedOffline = pending.any((e) => e.visitKey == _visitKey);
    });
  }

  Future<void> _createPreliminaryStore({bool confirmDistinctBranch = false}) async {
    if (!Get.isRegistered<ApiClient>()) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    final idemKey =
        await OfflineVisitStorageService.getOrCreatePreliminaryIdempotencyKey(
      _visitKey,
    );
    final service = PreliminaryStoreOnboardingService(
      apiClient: Get.find<ApiClient>(),
    );

    try {
      final res = await service.createPreliminaryStore(
        name: widget.visit.storeName,
        moduleId: _selectedModuleId,
        zoneId: _selectedZoneId,
        phone: _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : widget.visit.phone,
        address: widget.visit.address,
        latitude: widget.visit.latitude,
        longitude: widget.visit.longitude,
        commercialRegistrationNumber: _crController.text.trim().isNotEmpty
            ? _crController.text.trim()
            : null,
        idempotencyKey: idemKey,
        confirmDistinctBranch: confirmDistinctBranch,
      );

      if (!mounted) return;

      if (res == null) {
        // Network/offline failure -> persist locally with the exact same durable idempotency_key
        await OfflineVisitStorageService.savePendingPreliminaryStore(
          PendingPreliminaryStoreItem(
            idempotencyKey: idemKey,
            visitKey: _visitKey,
            name: widget.visit.storeName,
            moduleId: _selectedModuleId,
            zoneId: _selectedZoneId,
            phone: _phoneController.text.trim().isNotEmpty
                ? _phoneController.text.trim()
                : widget.visit.phone,
            address: widget.visit.address,
            latitude: widget.visit.latitude,
            longitude: widget.visit.longitude,
            commercialRegistrationNumber: _crController.text.trim().isNotEmpty
                ? _crController.text.trim()
                : null,
            confirmDistinctBranch: confirmDistinctBranch,
          ),
        );
        if (Get.isRegistered<OfflineVisitSyncManager>()) {
          await OfflineVisitSyncManager.to.refreshPendingCount();
        }
        setState(() {
          _isQueuedOffline = true;
          _errorMessage = 'preliminary_store_queued_offline'.tr;
          _isBusy = false;
        });
        return;
      }

      if (res.duplicateDetected) {
        setState(() {
          _duplicates = res.potentialDuplicates;
          _isBusy = false;
        });
        return;
      }

      await OfflineVisitStorageService.removePendingPreliminaryStore(idemKey);
      if (Get.isRegistered<OfflineVisitSyncManager>()) {
        await OfflineVisitSyncManager.to.refreshPendingCount();
      }
      setState(() {
        _duplicates = <Map<String, dynamic>>[];
        _qrModel = res.unifiedQr;
        _isQueuedOffline = false;
        _isBusy = false;
      });
    } catch (e) {
      await OfflineVisitStorageService.savePendingPreliminaryStore(
        PendingPreliminaryStoreItem(
          idempotencyKey: idemKey,
          visitKey: _visitKey,
          name: widget.visit.storeName,
          moduleId: _selectedModuleId,
          zoneId: _selectedZoneId,
          phone: _phoneController.text.trim().isNotEmpty
              ? _phoneController.text.trim()
              : widget.visit.phone,
          address: widget.visit.address,
          latitude: widget.visit.latitude,
          longitude: widget.visit.longitude,
          commercialRegistrationNumber: _crController.text.trim().isNotEmpty
              ? _crController.text.trim()
              : null,
          confirmDistinctBranch: confirmDistinctBranch,
          lastError: e.toString(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _isQueuedOffline = true;
        _errorMessage = 'preliminary_store_queued_offline'.tr;
        _isBusy = false;
      });
    }
  }

  Future<void> _reuseExistingStore(int existingStoreId) async {
    if (!Get.isRegistered<ApiClient>()) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    final service = PreliminaryStoreOnboardingService(
      apiClient: Get.find<ApiClient>(),
    );
    final qr = await service.getUnifiedStoreQr(existingStoreId);
    if (!mounted) return;
    setState(() {
      if (qr != null) {
        _qrModel = qr;
        _duplicates = <Map<String, dynamic>>[];
      } else {
        _errorMessage = 'unified_qr_load_failed'.tr;
      }
      _isBusy = false;
    });
  }

  Future<void> _issueClaimToken() async {
    if (_qrModel == null || !Get.isRegistered<ApiClient>()) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    final service = PreliminaryStoreOnboardingService(
      apiClient: Get.find<ApiClient>(),
    );
    final res = await service.issueMerchantClaimToken(
      storeId: _qrModel!.storeId,
      intendedPhone: _phoneController.text.trim().isNotEmpty
          ? _phoneController.text.trim()
          : null,
    );
    if (!mounted) return;
    setState(() {
      _issuedClaimToken = res?['claim_token']?.toString();
      if (_issuedClaimToken == null) {
        _errorMessage = 'claim_token_issue_failed'.tr;
      }
      _isBusy = false;
    });
  }

  Future<void> _completeContracting() async {
    if (_qrModel == null || !Get.isRegistered<ApiClient>()) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    final service = PreliminaryStoreOnboardingService(
      apiClient: Get.find<ApiClient>(),
    );
    final updated = await service.markStoreContracted(
      storeId: _qrModel!.storeId,
      commercialRegistrationNumber: _crController.text.trim().isNotEmpty
          ? _crController.text.trim()
          : null,
      contractSignedConfirmed: true,
    );
    if (!mounted) return;
    setState(() {
      if (updated != null) {
        _qrModel = updated;
      } else {
        _errorMessage = 'contracting_prerequisites_missing'.tr;
      }
      _isBusy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF2B3240) : const Color(0xFFD1F1DF);

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF30913F).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.qr_code_2,
                  color: Color(0xFF30913F),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'unified_store_qr_onboarding'.tr,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_qrModel != null)
                Chip(
                  label: Text(
                    '#${_qrModel!.storeId} • ${_qrModel!.lifecycleStage}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (_isQueuedOffline)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.cloud_off, size: 18, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'preliminary_store_queued_offline'.tr,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: _isBusy ? null : () => _createPreliminaryStore(),
                    child: Text('retry_sync'.tr),
                  ),
                ],
              ),
            ),

          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _errorMessage!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ),

          if (_qrModel == null) ...<Widget>[
            TextField(
              controller: _phoneController,
              decoration: InputDecoration(
                labelText: 'merchant_phone'.tr,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _crController,
              decoration: InputDecoration(
                labelText: 'commercial_registration_number'.tr,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF30913F),
                foregroundColor: Colors.white,
              ),
              onPressed: _isBusy ? null : () => _createPreliminaryStore(),
              icon: _isBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_business_outlined, size: 18),
              label: Text('create_preliminary_store_and_qr'.tr),
            ),
          ],

          if (_duplicates.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'potential_duplicates_found'.tr,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: Colors.orange,
              ),
            ),
            const SizedBox(height: 6),
            ..._duplicates.map(
              (Map<String, dynamic> d) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${d['name'] ?? ''} (#${d['id']})'),
                trailing: TextButton(
                  onPressed: _isBusy
                      ? null
                      : () => _reuseExistingStore(
                            int.tryParse('${d['id']}') ?? 0,
                          ),
                  child: Text('reuse_store'.tr),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _isBusy
                  ? null
                  : () => _createPreliminaryStore(confirmDistinctBranch: true),
              icon: const Icon(Icons.account_tree_outlined, size: 16),
              label: Text('confirm_distinct_branch'.tr),
            ),
          ],

          if (_qrModel != null) ...<Widget>[
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: QrImageView(
                  data: _qrModel!.unifiedQrUrl,
                  version: QrVersions.auto,
                  size: 160,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                _qrModel!.unifiedQrUrl,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: _qrModel!.unifiedQrUrl),
                    );
                    Get.snackbar('copied'.tr, _qrModel!.unifiedQrUrl);
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text('copy_link'.tr),
                ),
                OutlinedButton.icon(
                  onPressed: () => Share.share(_qrModel!.unifiedQrUrl),
                  icon: const Icon(Icons.share, size: 16),
                  label: Text('share_qr'.tr),
                ),
                OutlinedButton.icon(
                  onPressed: _isBusy ? null : _issueClaimToken,
                  icon: const Icon(Icons.vpn_key_outlined, size: 16),
                  label: Text('issue_merchant_claim_token'.tr),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Get.to(() => GrowthSmartMenuScreen(
                          storeId: _qrModel!.storeId,
                          storeName: _qrModel!.storeName,
                        ));
                  },
                  icon: const Icon(Icons.restaurant_menu_outlined, size: 16),
                  label: Text('manage_store_menu'.tr),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF30913F),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _isBusy || _qrModel!.isContracted
                      ? null
                      : _completeContracting,
                  icon: const Icon(Icons.verified_outlined, size: 16),
                  label: Text(
                    _qrModel!.isContracted
                        ? 'store_contracted'.tr
                        : 'complete_contracting'.tr,
                  ),
                ),
              ],
            ),
            if (_issuedClaimToken != null) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF30913F).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          _issuedClaimToken!,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _issuedClaimToken!),
                        );
                        Get.snackbar('copied'.tr, 'merchant_claim_token'.tr);
                      },
                      icon: const Icon(Icons.copy, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
