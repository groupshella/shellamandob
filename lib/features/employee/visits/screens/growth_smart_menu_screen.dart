import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import '../services/growth_smart_menu_service.dart';

class GrowthSmartMenuScreen extends StatefulWidget {
  final int storeId;
  final String storeName;

  const GrowthSmartMenuScreen({
    super.key,
    required this.storeId,
    required this.storeName,
  });

  @override
  State<GrowthSmartMenuScreen> createState() => _GrowthSmartMenuScreenState();
}

class _GrowthSmartMenuScreenState extends State<GrowthSmartMenuScreen> {
  late final GrowthSmartMenuService _service;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<Map<String, dynamic>> _sections = [];
  List<Map<String, dynamic>> _unassigned = [];
  Map<String, dynamic>? _lifecycle;
  List<Map<String, dynamic>> _revisions = [];

  @override
  void initState() {
    super.initState();
    _service = GrowthSmartMenuService(apiClient: Get.find<ApiClient>());
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _service.getOverview(widget.storeId);
      if (res.statusCode == 200 && res.body is Map<String, dynamic>) {
        final data = res.body['data'];
        if (data is Map<String, dynamic>) {
          _sections = (data['sections'] as List? ?? [])
              .whereType<Map<String, dynamic>>()
              .toList();
          _unassigned = (data['unassigned_items'] as List? ?? [])
              .whereType<Map<String, dynamic>>()
              .toList();
          _lifecycle = data['phase04_lifecycle'] is Map<String, dynamic>
              ? data['phase04_lifecycle'] as Map<String, dynamic>
              : null;
        }
        final revRes = await _service.listRevisions(widget.storeId);
        if (revRes.statusCode == 200 && revRes.body is Map<String, dynamic>) {
          final rawRevs = revRes.body['data']?['revisions'];
          if (rawRevs is List) {
            _revisions = rawRevs.whereType<Map<String, dynamic>>().toList();
          }
        }
      } else {
        _error = res.body is Map<String, dynamic>
            ? (res.body['message']?.toString() ?? 'smart_menu_load_failed'.tr)
            : 'smart_menu_offline_notice'.tr;
      }
    } catch (_) {
      _error = 'smart_menu_offline_notice'.tr;
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  static const Color _primaryGreen = Color(0xFF30913F);

  InputDecoration _dialogInputDecoration(
    String label,
    Color fillColor,
    Color borderColor,
    Color labelColor,
  ) {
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final headerBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final screenBg =
            isDark ? const Color(0xFF121418) : const Color(0xFFF6F5F8);
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final secondaryBtnBg =
            isDark ? const Color(0xFF232833) : Colors.white;
        final textColor = isDark ? Colors.white : const Color(0xFF111B18);
        final subTextColor =
            isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
        final borderColor =
            isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);

        return Scaffold(
          backgroundColor: screenBg,
          appBar: AppBar(
            backgroundColor: headerBg,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: true,
            leading: IconButton(
              onPressed: () => Get.back(),
              icon: Transform.flip(
                flipX: !isRtl,
                child: SvgPicture.asset(
                  'assets/image/figma_arrow_right.svg',
                  width: 24,
                  height: 24,
                  colorFilter: ColorFilter.mode(
                    textColor,
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
            title: Text(
              '${'smart_menu_dashboard_title'.tr} · ${widget.storeName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'refresh'.tr,
                icon: SvgPicture.asset(
                  'assets/image/figma_activation_refresh.svg',
                  width: 20,
                  height: 20,
                  colorFilter: ColorFilter.mode(textColor, BlendMode.srcIn),
                ),
                onPressed: _load,
              ),
              IconButton(
                tooltip: 'smart_menu_add_section'.tr,
                icon: Icon(
                  Icons.create_new_folder_outlined,
                  color: textColor,
                  size: 22,
                ),
                onPressed: _openAddSectionDialog,
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: headerBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _openAddProductDialog,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(
                    'smart_menu_add_product'.tr,
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
          body: RefreshIndicator(
            color: _primaryGreen,
            onRefresh: _load,
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: _primaryGreen),
                  )
                : _error != null
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 14,
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: double.infinity,
                                  height: 44,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _primaryGreen,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: _load,
                                    child: Text(
                                      'retry'.tr,
                                      style: const TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _buildLifecycleBanner(isDark, textColor),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 44,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: secondaryBtnBg,
                                      foregroundColor: textColor,
                                      side: BorderSide(color: borderColor),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    onPressed:
                                        _submitting ? null : _submitForReview,
                                    icon: const Icon(
                                      Icons.send_outlined,
                                      size: 17,
                                      color: _primaryGreen,
                                    ),
                                    label: Text(
                                      'smart_menu_submit_review'.tr,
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
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SizedBox(
                                  height: 44,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: secondaryBtnBg,
                                      foregroundColor: textColor,
                                      side: BorderSide(color: borderColor),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    onPressed: _openRevisionStatusSheet,
                                    icon: Icon(
                                      Icons.history_rounded,
                                      size: 17,
                                      color: subTextColor,
                                    ),
                                    label: Text(
                                      'smart_menu_revision_status'.tr,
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
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (_sections.isEmpty && _unassigned.isEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 36,
                              ),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: borderColor),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x0D000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: _primaryGreen.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Center(
                                      child: SvgPicture.asset(
                                        'assets/image/figma_shop.svg',
                                        width: 28,
                                        height: 28,
                                        colorFilter: const ColorFilter.mode(
                                          _primaryGreen,
                                          BlendMode.srcIn,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'smart_menu_empty'.tr,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: subTextColor,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _primaryGreen,
                                      side: const BorderSide(
                                        color: _primaryGreen,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                    ),
                                    onPressed: _openAddSectionDialog,
                                    icon: const Icon(
                                      Icons.create_new_folder_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      'smart_menu_add_section'.tr,
                                      style: const TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            ..._sections.map(
                              (s) => _buildSectionCard(
                                s,
                                cardBg: cardBg,
                                borderColor: borderColor,
                                textColor: textColor,
                                subTextColor: subTextColor,
                              ),
                            ),
                            if (_unassigned.isNotEmpty)
                              _buildSectionCard(
                                {
                                  'id': 0,
                                  'name': 'smart_menu_unassigned'.tr,
                                  'items': _unassigned,
                                },
                                isVirtual: true,
                                cardBg: cardBg,
                                borderColor: borderColor,
                                textColor: textColor,
                                subTextColor: subTextColor,
                              ),
                          ],
                        ],
                      ),
          ),
        );
      },
    );
  }

  Widget _buildSectionCard(
    Map<String, dynamic> sec, {
    bool isVirtual = false,
    required Color cardBg,
    required Color borderColor,
    required Color textColor,
    required Color subTextColor,
  }) {
    final items = (sec['items'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sec['name']?.toString() ?? '',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              if (!isVirtual)
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                  onPressed: () async {
                    await _service.deleteSection(
                        widget.storeId, (sec['id'] as num).toInt());
                    await _load();
                  },
                ),
            ],
          ),
          Divider(color: borderColor, height: 16),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'smart_menu_empty_section'.tr,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 13,
                  color: subTextColor,
                ),
              ),
            )
          else
            ...items.map((it) {
              final itemId = (it['id'] as num).toInt();
              final isAvail = it['is_available'] == true;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  it['name']?.toString() ?? '',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
                subtitle: Text(
                  '${it['price']} SAR',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    color: subTextColor,
                  ),
                ),
                trailing: Switch(
                  value: isAvail,
                  activeThumbColor: Colors.white,
                  activeTrackColor: _primaryGreen,
                  onChanged: (v) async {
                    await _service.toggleAvailability(
                        widget.storeId, itemId, v);
                    await _load();
                  },
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _openAddSectionDialog() async {
    final nameCtrl = TextEditingController();
    final nameEnCtrl = TextEditingController();
    final isDark =
        Get.isRegistered<ThemeController>() && Get.find<ThemeController>().darkTheme;
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final fillColor =
        isDark ? const Color(0xFF121418) : const Color(0xFFF6F5F8);
    final borderColor =
        isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
    final textColor = isDark ? Colors.white : const Color(0xFF111B18);
    final subTextColor =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'smart_menu_add_section'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: TextStyle(fontFamily: 'Tajawal', color: textColor),
              decoration: _dialogInputDecoration(
                'smart_menu_section_name'.tr,
                fillColor,
                borderColor,
                subTextColor,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameEnCtrl,
              style: TextStyle(fontFamily: 'Tajawal', color: textColor),
              decoration: _dialogInputDecoration(
                'smart_menu_section_name_en'.tr,
                fillColor,
                borderColor,
                subTextColor,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'cancel'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                color: subTextColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final res = await _service.createSection(
                widget.storeId,
                name: nameCtrl.text.trim(),
                nameEn: nameEnCtrl.text.trim(),
              );
              if ((res.statusCode == 200 || res.statusCode == 201) &&
                  ctx.mounted) {
                Navigator.of(ctx).pop();
                await _load();
              }
            },
            child: Text(
              'save'.tr,
              style: const TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddProductDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    int? selectedSectionId = _sections.isNotEmpty
        ? (_sections.first['id'] as num?)?.toInt()
        : null;
    XFile? pickedImage;
    final isDark =
        Get.isRegistered<ThemeController>() && Get.find<ThemeController>().darkTheme;
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final fillColor =
        isDark ? const Color(0xFF121418) : const Color(0xFFF6F5F8);
    final borderColor =
        isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
    final textColor = isDark ? Colors.white : const Color(0xFF111B18);
    final subTextColor =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: cardBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'smart_menu_add_product'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: TextStyle(fontFamily: 'Tajawal', color: textColor),
                  decoration: _dialogInputDecoration(
                    'smart_menu_product_name'.tr,
                    fillColor,
                    borderColor,
                    subTextColor,
                  ),
                ),
                const SizedBox(height: 10),
                if (_sections.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    initialValue: selectedSectionId,
                    dropdownColor: cardBg,
                    style: TextStyle(fontFamily: 'Tajawal', color: textColor),
                    decoration: _dialogInputDecoration(
                      'smart_menu_section'.tr,
                      fillColor,
                      borderColor,
                      subTextColor,
                    ),
                    items: _sections
                        .map((s) => DropdownMenuItem<int?>(
                              value: (s['id'] as num?)?.toInt(),
                              child: Text(s['name']?.toString() ?? ''),
                            ))
                        .toList(),
                    onChanged: (v) => setModalState(() => selectedSectionId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: descCtrl,
                  style: TextStyle(fontFamily: 'Tajawal', color: textColor),
                  decoration: _dialogInputDecoration(
                    'smart_menu_description'.tr,
                    fillColor,
                    borderColor,
                    subTextColor,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceCtrl,
                  style: TextStyle(fontFamily: 'Tajawal', color: textColor),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dialogInputDecoration(
                    'smart_menu_price'.tr,
                    fillColor,
                    borderColor,
                    subTextColor,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      final img = await ImagePicker()
                          .pickImage(source: ImageSource.gallery);
                      if (img != null) setModalState(() => pickedImage = img);
                    },
                    icon: const Icon(
                      Icons.image_outlined,
                      size: 18,
                      color: _primaryGreen,
                    ),
                    label: Text(
                      pickedImage?.name ?? 'smart_menu_pick_image'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'cancel'.tr,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  color: subTextColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final price = double.tryParse(priceCtrl.text.trim()) ?? -1;
                if (price < 0 || nameCtrl.text.trim().isEmpty) return;
                final res = await _service.createItem(widget.storeId, {
                  'name': nameCtrl.text.trim(),
                  'section_id': selectedSectionId,
                  'description': descCtrl.text.trim(),
                  'price': price,
                });
                if ((res.statusCode == 200 || res.statusCode == 201) &&
                    res.body is Map<String, dynamic>) {
                  final createdId = (res.body['data']?['id'] as num?)?.toInt();
                  if (pickedImage != null && createdId != null) {
                    await _service.uploadItemImage(
                        widget.storeId, createdId, pickedImage!);
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _load();
                }
              },
              child: Text(
                'save'.tr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLifecycleBanner(bool isDark, Color textColor) {
    final latest = _lifecycle?['latest_revision'] as Map<String, dynamic>?;
    final hasPublished = _lifecycle?['has_published_menu'] == true;
    final status = latest?['status']?.toString() ?? 'draft';

    Color accent = const Color(0xFFB45309);
    Color bg = isDark
        ? const Color(0xFF2A2418)
        : const Color(0xFFFEF9C3);
    IconData icon = Icons.info_outline;
    String text = 'smart_menu_draft_notice'.tr;

    if (hasPublished) {
      accent = _primaryGreen;
      bg = isDark
          ? _primaryGreen.withValues(alpha: 0.16)
          : const Color(0xFFEBFEED);
      icon = Icons.check_circle_outline;
      final pubRev =
          _lifecycle?['published_revision'] as Map<String, dynamic>?;
      text =
          '${'smart_menu_published_banner'.tr} (#${pubRev?['revision_number'] ?? ''})';
    } else if (status == 'under_review') {
      accent = const Color(0xFF0284C7);
      bg = isDark
          ? const Color(0xFF172536)
          : const Color(0xFFEBF7FF);
      icon = Icons.hourglass_top_outlined;
      text = 'smart_menu_under_review_banner'.tr;
    } else if (status == 'changes_requested') {
      accent = Colors.redAccent;
      bg = isDark
          ? const Color(0xFF2B1A1D)
          : const Color(0xFFFEF2F2);
      icon = Icons.error_outline;
      text =
          '${'smart_menu_changes_requested_banner'.tr} ${latest?['review_feedback'] ?? ''}';
    } else if (status == 'approved') {
      accent = _primaryGreen;
      bg = isDark
          ? _primaryGreen.withValues(alpha: 0.16)
          : const Color(0xFFDDF3E4);
      icon = Icons.verified_outlined;
      text = 'smart_menu_approved_banner'.tr;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitForReview() async {
    setState(() => _submitting = true);
    try {
      final fp = _lifecycle?['draft_fingerprint']?.toString();
      final res = await _service.submitForReview(
        widget.storeId,
        expectedDraftFingerprint: fp,
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        await _load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('smart_menu_submit_success'.tr)),
          );
        }
      } else if (mounted) {
        final msg = res.body is Map<String, dynamic>
            ? (res.body['message']?.toString() ?? 'smart_menu_offline_notice'.tr)
            : 'smart_menu_offline_notice'.tr;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('smart_menu_offline_notice'.tr)),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openRevisionStatusSheet() async {
    final isDark =
        Get.isRegistered<ThemeController>() && Get.find<ThemeController>().darkTheme;
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final itemBg = isDark ? const Color(0xFF121418) : const Color(0xFFF6F5F8);
    final borderColor =
        isDark ? const Color(0xFF2B3240) : const Color(0xFFE5E7EB);
    final textColor = isDark ? Colors.white : const Color(0xFF111B18);
    final subTextColor =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'smart_menu_revision_status'.tr,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          const SizedBox(height: 12),
          if (_revisions.isEmpty)
            Text(
              'smart_menu_no_revisions'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 13,
                color: subTextColor,
              ),
            )
          else
            ..._revisions.map((r) {
              final fb = r['review_feedback']?.toString();
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: itemBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: ListTile(
                  title: Text(
                    '#${r['revision_number']} · ${r['status']}',
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: textColor,
                    ),
                  ),
                  subtitle: fb != null && fb.isNotEmpty
                      ? Text(
                          fb,
                          style: const TextStyle(
                            fontFamily: 'Tajawal',
                            color: Colors.redAccent,
                            fontSize: 12,
                          ),
                        )
                      : Text(
                          '${r['items_count'] ?? 0} ${'smart_menu_items_count'.tr}',
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 12,
                            color: subTextColor,
                          ),
                        ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
