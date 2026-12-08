import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sixam_mart/api/api_client.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${'smart_menu_dashboard_title'.tr} · ${widget.storeName}'),
        actions: [
          IconButton(
            tooltip: 'refresh'.tr,
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
          IconButton(
            tooltip: 'smart_menu_add_section'.tr,
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: _openAddSectionDialog,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddProductDialog,
        icon: const Icon(Icons.add),
        label: Text('smart_menu_add_product'.tr),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _load,
                        child: Text('retry'.tr),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildLifecycleBanner(),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _submitting ? null : _submitForReview,
                            icon: const Icon(Icons.send_outlined, size: 18),
                            label: Text('smart_menu_submit_review'.tr),
                          ),
                          OutlinedButton.icon(
                            onPressed: _openRevisionStatusSheet,
                            icon: const Icon(Icons.history, size: 18),
                            label: Text('smart_menu_revision_status'.tr),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_sections.isEmpty && _unassigned.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: Text('smart_menu_empty'.tr)),
                        )
                      else ...[
                        ..._sections.map(_buildSectionCard),
                        if (_unassigned.isNotEmpty)
                          _buildSectionCard({
                            'id': 0,
                            'name': 'smart_menu_unassigned'.tr,
                            'items': _unassigned,
                          }, isVirtual: true),
                      ],
                    ],
                  ),
      ),
    );
  }

  Widget _buildSectionCard(Map<String, dynamic> sec, {bool isVirtual = false}) {
    final items = (sec['items'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    sec['name']?.toString() ?? '',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                if (!isVirtual)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () async {
                      await _service.deleteSection(
                          widget.storeId, (sec['id'] as num).toInt());
                      await _load();
                    },
                  ),
              ],
            ),
            const Divider(),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('smart_menu_empty_section'.tr),
              )
            else
              ...items.map((it) {
                final itemId = (it['id'] as num).toInt();
                final isAvail = it['is_available'] == true;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(it['name']?.toString() ?? ''),
                  subtitle: Text('${it['price']} SAR'),
                  trailing: Switch(
                    value: isAvail,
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
      ),
    );
  }

  Future<void> _openAddSectionDialog() async {
    final nameCtrl = TextEditingController();
    final nameEnCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('smart_menu_add_section'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration:
                  InputDecoration(labelText: 'smart_menu_section_name'.tr),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameEnCtrl,
              decoration:
                  InputDecoration(labelText: 'smart_menu_section_name_en'.tr),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('cancel'.tr)),
          ElevatedButton(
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
            child: Text('save'.tr),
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

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('smart_menu_add_product'.tr),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration:
                      InputDecoration(labelText: 'smart_menu_product_name'.tr),
                ),
                const SizedBox(height: 8),
                if (_sections.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    initialValue: selectedSectionId,
                    decoration:
                        InputDecoration(labelText: 'smart_menu_section'.tr),
                    items: _sections
                        .map((s) => DropdownMenuItem<int?>(
                              value: (s['id'] as num?)?.toInt(),
                              child: Text(s['name']?.toString() ?? ''),
                            ))
                        .toList(),
                    onChanged: (v) => setModalState(() => selectedSectionId = v),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration:
                      InputDecoration(labelText: 'smart_menu_description'.tr),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'smart_menu_price'.tr),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final img = await ImagePicker()
                        .pickImage(source: ImageSource.gallery);
                    if (img != null) setModalState(() => pickedImage = img);
                  },
                  icon: const Icon(Icons.image_outlined),
                  label: Text(pickedImage?.name ?? 'smart_menu_pick_image'.tr),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('cancel'.tr)),
            ElevatedButton(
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
              child: Text('save'.tr),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLifecycleBanner() {
    final latest = _lifecycle?['latest_revision'] as Map<String, dynamic>?;
    final hasPublished = _lifecycle?['has_published_menu'] == true;
    final status = latest?['status']?.toString() ?? 'draft';

    Color bg = const Color(0xFFFEF9C3);
    IconData icon = Icons.info_outline;
    String text = 'smart_menu_draft_notice'.tr;

    if (hasPublished) {
      bg = const Color(0xFFEBFEED);
      icon = Icons.check_circle_outline;
      final pubRev =
          _lifecycle?['published_revision'] as Map<String, dynamic>?;
      text =
          '${'smart_menu_published_banner'.tr} (#${pubRev?['revision_number'] ?? ''})';
    } else if (status == 'under_review') {
      bg = const Color(0xFFEBF7FF);
      icon = Icons.hourglass_top_outlined;
      text = 'smart_menu_under_review_banner'.tr;
    } else if (status == 'changes_requested') {
      bg = const Color(0xFFFEF2F2);
      icon = Icons.error_outline;
      text =
          '${'smart_menu_changes_requested_banner'.tr} ${latest?['review_feedback'] ?? ''}';
    } else if (status == 'approved') {
      bg = const Color(0xFFDDF3E4);
      icon = Icons.verified_outlined;
      text = 'smart_menu_approved_banner'.tr;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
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
    await showModalBottomSheet<void>(
      context: context,
      builder: (_) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'smart_menu_revision_status'.tr,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (_revisions.isEmpty)
            Text('smart_menu_no_revisions'.tr)
          else
            ..._revisions.map((r) {
              final fb = r['review_feedback']?.toString();
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('#${r['revision_number']} · ${r['status']}'),
                  subtitle: fb != null && fb.isNotEmpty
                      ? Text(fb, style: const TextStyle(color: Colors.red))
                      : Text('${r['items_count'] ?? 0} ${'smart_menu_items_count'.tr}'),
                ),
              );
            }),
        ],
      ),
    );
  }
}
