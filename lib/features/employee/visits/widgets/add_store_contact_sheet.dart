import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/store_visits_controller.dart';

/// Bottom sheet matching Figma `9699:6272` (إضافة جهة اتصال بالمتجر).
class AddStoreContactSheet extends StatefulWidget {
  final int storeId;
  final int? marketerVisitId;

  const AddStoreContactSheet({
    super.key,
    required this.storeId,
    this.marketerVisitId,
  });

  static Future<void> show(
    BuildContext context, {
    required int storeId,
    int? marketerVisitId,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddStoreContactSheet(
        storeId: storeId,
        marketerVisitId: marketerVisitId,
      ),
    );
  }

  @override
  State<AddStoreContactSheet> createState() => _AddStoreContactSheetState();
}

class _AddStoreContactSheetState extends State<AddStoreContactSheet> {
  static const Color _green = Color(0xFF30913F);
  static const Color _headlineLight = Color(0xFF111B18);
  static const Color _bodyGray = Color(0xFF6B7280);
  static const Color _inputBgLight = Color(0xFFF6F5F8);

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();

  String _selectedRole = 'owner';
  String _selectedLang = 'ar';
  bool _whatsappConsent = true;
  bool _saving = false;

  static const List<Map<String, String>> _roles = [
    {'key': 'owner', 'label': 'role_owner'},
    {'key': 'partner', 'label': 'role_partner'},
    {'key': 'manager', 'label': 'role_branch_manager'},
    {'key': 'cashier', 'label': 'role_cashier'},
    {'key': 'worker', 'label': 'role_worker'},
    {'key': 'marketer', 'label': 'role_marketer'},
    {'key': 'driver', 'label': 'role_driver'},
  ];

  static const List<Map<String, String>> _languages = [
    {'code': 'ar', 'label': 'العربية', 'short': 'AR'},
    {'code': 'en', 'label': 'English', 'short': 'EN'},
    {'code': 'ur', 'label': 'اردو (Urdu)', 'short': 'UR'},
    {'code': 'bn', 'label': 'বাংলা (Bengali)', 'short': 'BN'},
    {'code': 'hi', 'label': 'हिन्दी (Hindi)', 'short': 'HI'},
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  bool get _canSave =>
      !_saving &&
      _nameCtrl.text.trim().isNotEmpty &&
      _phoneCtrl.text.trim().length >= 8;

  String _normalizeSaudiPhone(String raw) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    final normalized = StringBuffer();
    for (final rune in raw.runes) {
      final ch = String.fromCharCode(rune);
      final arIdx = arabic.indexOf(ch);
      if (arIdx >= 0) {
        normalized.write(arIdx);
      } else {
        final faIdx = persian.indexOf(ch);
        if (faIdx >= 0) {
          normalized.write(faIdx);
        } else {
          normalized.write(ch);
        }
      }
    }
    final digits = normalized.toString().replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.startsWith('+966')) {
      final rest = digits.substring(4).replaceFirst(RegExp(r'^0+'), '');
      return '+966$rest';
    }
    if (digits.startsWith('966')) {
      final rest = digits.substring(3).replaceFirst(RegExp(r'^0+'), '');
      return '+966$rest';
    }
    if (digits.startsWith('+')) return digits;
    final clean = digits.replaceFirst(RegExp(r'^0+'), '');
    return '+966$clean';
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    bool ok = false;
    try {
      final phone = _normalizeSaudiPhone(_phoneCtrl.text.trim());
      final controller = Get.find<StoreVisitsController>();
      ok = await controller.addStoreContact(
        storeId: widget.storeId,
        name: _nameCtrl.text.trim(),
        role: _selectedRole,
        phone: phone,
        preferredLanguage: _selectedLang,
        whatsappConsent: _whatsappConsent,
        marketerVisitId: widget.marketerVisitId,
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? Theme.of(context).cardColor : Colors.white;
    final headlineColor = isDark ? Colors.white : _headlineLight;
    final subColor = isDark ? Colors.white70 : _bodyGray;
    final inputBg = isDark ? Colors.white10 : _inputBgLight;
    final chipBorder = isDark ? Colors.white24 : const Color(0xFFE5E7EB);

    final maxSheetHeight = MediaQuery.of(context).size.height * 0.88;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : const Color(0xFFD1D5DB),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    'add_store_contact_title'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: headlineColor,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'contact_role_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _roles.map((r) {
                    final selected = _selectedRole == r['key'];
                    return InkWell(
                      onTap: () => setState(() => _selectedRole = r['key']!),
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 9),
                        decoration: BoxDecoration(
                          color: selected
                              ? _green.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: selected ? _green : chipBorder,
                            width: selected ? 1.4 : 1,
                          ),
                        ),
                        child: Text(
                          r['label']!.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 13,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? _green : headlineColor,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text(
                  'contact_full_name_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _nameCtrl,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 14,
                      color: headlineColor,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'contact_full_name_hint'.tr,
                      hintStyle: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: subColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'contact_whatsapp_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          onChanged: (_) => setState(() {}),
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 14,
                            color: headlineColor,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: '5xxxxxxxx',
                            hintStyle: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 13,
                              color: subColor,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 22,
                        color: chipBorder,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      Text(
                        '+966',
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headlineColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.chat_rounded, color: _green, size: 20),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'contact_preferred_lang_label'.tr,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: headlineColor,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _languages.map((lang) {
                    final selected = _selectedLang == lang['code'];
                    return InkWell(
                      onTap: () =>
                          setState(() => _selectedLang = lang['code']!),
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? _green.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: selected ? _green : chipBorder,
                            width: selected ? 1.4 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: selected
                                    ? _green
                                    : (isDark
                                        ? Colors.white12
                                        : const Color(0xFFE5E7EB)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                lang['short']!,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: selected ? Colors.white : subColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              lang['label']!,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected ? _green : headlineColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () =>
                      setState(() => _whatsappConsent = !_whatsappConsent),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _whatsappConsent
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          color: _whatsappConsent ? _green : subColor,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'contact_whatsapp_consent_title'.tr,
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: headlineColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'contact_whatsapp_consent_desc'.tr,
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 12,
                                  color: subColor,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
                // Sticky Save Contact button pinned above the keyboard (Damascus Item #8)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  decoration: BoxDecoration(
                    color: sheetBg,
                    border: Border(
                      top: BorderSide(color: chipBorder, width: 0.8),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _canSave ? _save : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            isDark ? Colors.white12 : const Color(0xFFE5E7EB),
                        disabledForegroundColor:
                            isDark ? Colors.white38 : const Color(0xFF6B7280),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.2, color: Colors.white),
                            )
                          : Text(
                              'save_contact_btn'.tr,
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
