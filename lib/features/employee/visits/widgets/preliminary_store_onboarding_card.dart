import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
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

  static const Color _primaryGreen = Color(0xFF30913F);

  Widget _buildSecondaryActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    required Color bgColor,
    required Color borderColor,
    required Color textColor,
  }) {
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: textColor,
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 17, color: _primaryGreen),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required Color fillColor,
    required Color borderColor,
    required Color labelColor,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 13,
        color: labelColor,
      ),
      filled: true,
      fillColor: fillColor,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryGreen, width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final surfaceBg =
            isDark ? const Color(0xFF121418) : const Color(0xFFF6F5F8);
        final secondaryBtnBg =
            isDark ? const Color(0xFF232833) : const Color(0xFFF9FAFB);
        final textColor = isDark ? Colors.white : const Color(0xFF111B18);
        final subTextColor =
            isDark ? const Color(0xFF9CA3AF) : const Color(0xFF555555);
        final borderColor =
            isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);

        final stageKey = _qrModel?.lifecycleStage ?? 'preliminary';
        final stageLabel = stageKey.tr;
        final isStagePositive = _qrModel?.isContracted == true ||
            stageKey == 'contracted' ||
            stageKey == 'activated' ||
            stageKey == 'active';
        final stageBg = isStagePositive
            ? _primaryGreen.withValues(alpha: 0.12)
            : (isDark
                ? const Color(0xFF2A2418)
                : const Color(0xFFFFF7ED));
        final stageFg = isStagePositive
            ? _primaryGreen
            : (isDark
                ? const Color(0xFFFBBF24)
                : const Color(0xFFB45309));

        return Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _primaryGreen.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/image/figma_kpi_qr_scan.svg',
                        width: 20,
                        height: 20,
                        colorFilter: const ColorFilter.mode(
                          _primaryGreen,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'unified_store_qr_onboarding'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  if (_qrModel != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: stageBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: stageFg.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        '$stageLabel · #${_qrModel!.storeId}',
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: stageFg,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),

              if (_isQueuedOffline)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF2A2418)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      SvgPicture.asset(
                        'assets/image/figma_visit_warning.svg',
                        width: 18,
                        height: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'preliminary_store_queued_offline'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 12,
                            color: textColor,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed:
                            _isBusy ? null : () => _createPreliminaryStore(),
                        child: Text(
                          'retry_sync'.tr,
                          style: const TextStyle(
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w700,
                            color: _primaryGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              if (_errorMessage != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF2B1A1D)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .error
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),

              if (_qrModel == null) ...<Widget>[
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    color: textColor,
                  ),
                  decoration: _fieldDecoration(
                    label: 'merchant_phone'.tr,
                    fillColor: surfaceBg,
                    borderColor: borderColor,
                    labelColor: subTextColor,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _crController,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    color: textColor,
                  ),
                  decoration: _fieldDecoration(
                    label: 'commercial_registration_number'.tr,
                    fillColor: surfaceBg,
                    borderColor: borderColor,
                    labelColor: subTextColor,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed:
                        _isBusy ? null : () => _createPreliminaryStore(),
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
                    label: Text(
                      'create_preliminary_store_and_qr'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],

              if (_duplicates.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'potential_duplicates_found'.tr,
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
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
                    title: Text(
                      '${d['name'] ?? ''} (#${d['id']})',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: textColor,
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: _isBusy
                          ? null
                          : () => _reuseExistingStore(
                                int.tryParse('${d['id']}') ?? 0,
                              ),
                      child: Text(
                        'reuse_store'.tr,
                        style: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontWeight: FontWeight.w700,
                          color: _primaryGreen,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isBusy
                        ? null
                        : () => _createPreliminaryStore(
                              confirmDistinctBranch: true,
                            ),
                    icon: const Icon(Icons.account_tree_outlined, size: 16),
                    label: Text(
                      'confirm_distinct_branch'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],

              if (_qrModel != null) ...<Widget>[
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor),
                    ),
                    child: QrImageView(
                      data: _qrModel!.displayQrUrl,
                      version: QrVersions.auto,
                      size: 164,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: surfaceBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      _qrModel!.displayQrUrl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        color: subTextColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _buildSecondaryActionButton(
                        icon: Icons.copy_rounded,
                        label: 'copy_link'.tr,
                        bgColor: secondaryBtnBg,
                        borderColor: borderColor,
                        textColor: textColor,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _qrModel!.displayQrUrl),
                          );
                          Get.snackbar('copied'.tr, _qrModel!.displayQrUrl);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSecondaryActionButton(
                        icon: Icons.share_outlined,
                        label: 'share_qr'.tr,
                        bgColor: secondaryBtnBg,
                        borderColor: borderColor,
                        textColor: textColor,
                        onPressed: () async {
                          final rawPhone = _phoneController.text.trim().isNotEmpty
                              ? _phoneController.text.trim()
                              : (widget.visit.decisionMakerPhone ?? widget.visit.phone);
                          var clean = rawPhone.replaceAll(RegExp(r'\D'), '');
                          if (clean.startsWith('05')) {
                            clean = '966${clean.substring(1)}';
                          } else if (clean.startsWith('5') && clean.length == 9) {
                            clean = '966$clean';
                          }
                          final msg = _qrModel!.displayQrUrl;
                          await Clipboard.setData(ClipboardData(text: msg));
                          if (clean.isNotEmpty) {
                            final waUri = Uri.parse(
                              'https://wa.me/$clean?text=${Uri.encodeComponent(msg)}',
                            );
                            if (await canLaunchUrl(waUri)) {
                              await launchUrl(waUri, mode: LaunchMode.externalApplication);
                              return;
                            }
                          }
                          Get.snackbar('copied'.tr, msg);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _buildSecondaryActionButton(
                        icon: Icons.restaurant_menu_rounded,
                        label: 'manage_store_menu'.tr,
                        bgColor: secondaryBtnBg,
                        borderColor: borderColor,
                        textColor: textColor,
                        onPressed: () {
                          Get.to(() => GrowthSmartMenuScreen(
                                storeId: _qrModel!.storeId,
                                storeName: _qrModel!.storeName,
                              ));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSecondaryActionButton(
                        icon: Icons.vpn_key_outlined,
                        label: 'issue_merchant_claim_token'.tr,
                        bgColor: secondaryBtnBg,
                        borderColor: borderColor,
                        textColor: textColor,
                        onPressed: _isBusy ? null : _issueClaimToken,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          _primaryGreen.withValues(alpha: 0.45),
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isBusy || _qrModel!.isContracted
                        ? null
                        : _completeContracting,
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: Text(
                      _qrModel!.isContracted
                          ? 'store_contracted'.tr
                          : 'complete_contracting'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (_issuedClaimToken != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _primaryGreen.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _primaryGreen.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              _issuedClaimToken!,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: textColor,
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
                          icon: Icon(
                            Icons.copy_rounded,
                            size: 18,
                            color: _primaryGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}
