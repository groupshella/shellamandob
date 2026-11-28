import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';
import 'package:sixam_mart/util/app_constants.dart';

/// A growth specialist records a driver/marketer they recruited in the field
/// (with the person's explicit consent), so the recruitment is kept under the
/// specialist's account in the system instead of a WhatsApp group.
class RecruitCandidatesScreen extends StatefulWidget {
  const RecruitCandidatesScreen({super.key});

  @override
  State<RecruitCandidatesScreen> createState() => _RecruitCandidatesScreenState();
}

class _RecruitCandidatesScreenState extends State<RecruitCandidatesScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();
  String _type = 'driver';
  bool _consent = false;
  bool _saving = false;
  bool _loading = true;
  List<Map<String, dynamic>> _candidates = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Get.find<ApiClient>().getData(
        AppConstants.marketerRecruitsUri,
        headers: {'X-No-ETag': '1', 'Cache-Control': 'no-cache'},
      );
      final body = res.body;
      final data = (res.statusCode == 200 && body is Map) ? body['data'] : null;
      final list = data is Map ? data['candidates'] : null;
      _candidates = list is List ? list.map((e) => Map<String, dynamic>.from(e)).toList() : [];
    } catch (e) {
      debugPrint('⚠️ [RecruitCandidates] load: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_nameController.text.trim().length < 3) {
      showCustomSnackBar('recruit_name_required'.tr, isError: true);
      return;
    }
    if (!RegExp(r'^(05|5|9665|\+9665)\d{8}$').hasMatch(_phoneController.text.replaceAll(' ', ''))) {
      showCustomSnackBar('visit_saudi_mobile_required'.tr, isError: true);
      return;
    }
    if (!_consent) {
      showCustomSnackBar('recruit_consent_required'.tr, isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await Get.find<ApiClient>().postData(
        AppConstants.marketerRecruitsUri,
        {
          'candidate_type': _type,
          'name': _nameController.text.trim(),
          'phone': _phoneController.text.trim(),
          'notes': _notesController.text.trim(),
          'consent_confirmed': true,
        },
        handleError: false,
      );
      if (res.statusCode == 200) {
        showCustomSnackBar('recruit_saved_successfully'.tr, isError: false);
        _nameController.clear();
        _phoneController.clear();
        _notesController.clear();
        _consent = false;
        await _load();
      } else {
        showCustomSnackBar((res.body?['message'] ?? 'something_went_wrong'.tr).toString(), isError: true, showDuration: 4);
      }
    } catch (e) {
      showCustomSnackBar('something_went_wrong'.tr, isError: true);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Get.find<ThemeController>().darkTheme;
    final Color pageBg = isDark ? const Color(0xFF111827) : const Color(0xFFF9FAFB);
    final Color cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final Color darkText = isDark ? Colors.white : const Color(0xFF111827);
    final Color subText = isDark ? const Color(0xFF94A3B8) : const Color(0xFF6B7280);
    final Color inputFill = isDark ? const Color(0xFF111827) : const Color(0xFFF6F5F8);

    InputDecoration deco(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: 'Tajawal', fontSize: 13, color: subText),
          filled: true,
          fillColor: inputFill,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: _primaryGreen, width: 1.2),
          ),
        );
    final TextStyle labelStyle = TextStyle(fontFamily: 'Tajawal', fontSize: 13, fontWeight: FontWeight.w600, color: darkText);
    final TextStyle inputStyle = TextStyle(fontFamily: 'Tajawal', fontSize: 14, color: darkText);

    Widget typeChip(String key, String label, IconData icon) {
      final selected = _type == key;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _type = key),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? _primaryGreen.withValues(alpha: 0.12) : inputFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? _primaryGreen : Colors.transparent),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: selected ? _primaryGreen : subText),
                const SizedBox(width: 6),
                Text(label, style: labelStyle.copyWith(color: selected ? _primaryGreen : darkText)),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        title: Text('recruit_candidates_title'.tr,
            style: TextStyle(fontFamily: 'Tajawal', fontSize: 18, fontWeight: FontWeight.w700, color: darkText)),
        centerTitle: true,
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: darkText),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: RefreshIndicator(
        color: _primaryGreen,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('recruit_candidates_desc'.tr,
                      style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: subText, height: 1.5)),
                  const SizedBox(height: 14),
                  Row(children: [
                    typeChip('driver', 'role_driver'.tr, Icons.delivery_dining_outlined),
                    const SizedBox(width: 10),
                    typeChip('marketer', 'role_marketer'.tr, Icons.campaign_outlined),
                  ]),
                  const SizedBox(height: 14),
                  Text('recruit_name_label'.tr, style: labelStyle),
                  const SizedBox(height: 6),
                  TextField(controller: _nameController, style: inputStyle, decoration: deco('enter_name'.tr)),
                  const SizedBox(height: 12),
                  Text('phone_number'.tr, style: labelStyle),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _phoneController,
                    style: inputStyle,
                    keyboardType: TextInputType.phone,
                    decoration: deco('05XXXXXXXX'),
                  ),
                  const SizedBox(height: 12),
                  Text('recruit_notes_label'.tr, style: labelStyle),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _notesController,
                    style: inputStyle,
                    maxLines: 3,
                    minLines: 1,
                    decoration: deco('recruit_notes_hint'.tr),
                  ),
                  CheckboxListTile(
                    value: _consent,
                    onChanged: (v) => setState(() => _consent = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: _primaryGreen,
                    title: Text('recruit_consent_label'.tr, style: labelStyle),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryGreen,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _saving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text('recruit_save_btn'.tr,
                              style: const TextStyle(fontFamily: 'Tajawal', fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('recruit_my_candidates'.tr,
                style: TextStyle(fontFamily: 'Tajawal', fontSize: 15, fontWeight: FontWeight.w700, color: darkText)),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator(color: _primaryGreen)),
              )
            else if (_candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text('recruit_no_candidates'.tr, style: TextStyle(fontFamily: 'Tajawal', fontSize: 13, color: subText)),
                ),
              )
            else
              ..._candidates.map((c) {
                final isDriver = c['candidate_type'] == 'driver';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: _primaryGreen.withValues(alpha: 0.12),
                        child: Icon(isDriver ? Icons.delivery_dining_outlined : Icons.campaign_outlined,
                            size: 18, color: _primaryGreen),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${c['name'] ?? ''}',
                                style: TextStyle(fontFamily: 'Tajawal', fontSize: 14, fontWeight: FontWeight.w700, color: darkText)),
                            Text('${c['phone'] ?? ''} · ${isDriver ? 'role_driver'.tr : 'role_marketer'.tr}',
                                style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: subText)),
                          ],
                        ),
                      ),
                      Text('recruit_status_${c['status'] ?? 'pending'}'.tr,
                          style: const TextStyle(fontFamily: 'Tajawal', fontSize: 12, fontWeight: FontWeight.w600, color: _primaryGreen)),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
