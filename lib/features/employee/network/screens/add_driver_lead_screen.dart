import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/api/api_client.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';
import 'package:sixam_mart/common/widgets/custom_snackbar.dart';
import 'package:sixam_mart/util/app_constants.dart';
import 'potential_logistic_company_screen.dart';

/// [R11] Driver registration matching Figma 10049:76471 & 10052:92397.
/// Routes company-employed drivers directly into [PotentialLogisticCompanyScreen] (R12).
class AddDriverLeadScreen extends StatefulWidget {
  const AddDriverLeadScreen({super.key});

  @override
  State<AddDriverLeadScreen> createState() => _AddDriverLeadScreenState();
}

class _AddDriverLeadScreenState extends State<AddDriverLeadScreen> {
  static const Color _brandGreen = Color(0xFF30913F);
  static const Color _darkText = Color(0xFF111B18);

  String? _vehicleOwnership;
  String? _workNature;
  String? _classification;
  String? _vehicleType;
  final String _preferredLanguage = 'ar';
  bool _whatsappConsent = false;
  bool _submitting = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onFormChanged);
    _phoneController.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFormChanged);
    _phoneController.removeListener(_onFormChanged);
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _nameController.text.trim().isNotEmpty &&
      _phoneController.text.trim().isNotEmpty &&
      _vehicleOwnership != null &&
      _workNature != null &&
      _classification != null &&
      _vehicleType != null;

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      showCustomSnackBar('driver_name_phone_required'.tr, isError: true);
      return;
    }

    final ownership = _vehicleOwnership ?? 'personal';
    final workNature = _workNature ?? 'self_employed';
    final classification = _classification ?? 'independent';
    final vehicleType = _vehicleType ?? 'bicycle';

    setState(() => _submitting = true);
    double? lat;
    double? lng;
    try {
      final pos = await Geolocator.getLastKnownPosition();
      lat = pos?.latitude;
      lng = pos?.longitude;
    } catch (_) {}

    try {
      final res = await Get.find<ApiClient>().postData(
        AppConstants.marketerDriverLeadsUri,
        {
          'vehicle_ownership': ownership,
          'work_nature': workNature,
          'driver_classification': classification,
          'vehicle_type': vehicleType,
          'name': name,
          'phone': phone,
          'preferred_language': _preferredLanguage,
          'whatsapp_consent': _whatsappConsent,
          if (lat != null) 'latitude': lat,
          if (lng != null) 'longitude': lng,
        },
        handleError: false,
      );

      if (res.statusCode == 200 || res.statusCode == 201) {
        final data = res.body is Map ? res.body['data'] : null;
        final int? driverId = data is Map ? (data['id'] as num?)?.toInt() : null;
        final bool openCompany = data is Map && data['should_open_company_form'] == true;

        showCustomSnackBar('driver_saved_success'.tr, isError: false);
        if (openCompany) {
          Get.off(
            () => PotentialLogisticCompanyScreen(
              driverLeadId: driverId,
              initialLat: lat,
              initialLng: lng,
            ),
          );
        } else {
          Get.back(result: true);
        }
      } else {
        showCustomSnackBar('driver_save_failed'.tr, isError: true);
      }
    } catch (_) {
      showCustomSnackBar('driver_save_failed'.tr, isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Get.find<ThemeController>().darkTheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final screenBg = isDark ? const Color(0xFF121418) : const Color(0xFFFCFCFD);
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final inputFill = isDark ? const Color(0xFF252B37) : const Color(0xFFF6F5F8);
    final textDark = isDark ? Colors.white : _darkText;
    final textSub = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final subtleBorder = isDark ? const Color(0xFF2C3240) : const Color(0xFFF1F2F4);

    return Scaffold(
      backgroundColor: screenBg,
      appBar: AppBar(
        backgroundColor: screenBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Transform(
            alignment: Alignment.center,
            transform: isRtl ? Matrix4.identity() : Matrix4.rotationY(math.pi),
            child: SvgPicture.asset(
              'assets/image/figma_activation_arrow_right.svg',
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(textDark, BlendMode.srcIn),
            ),
          ),
          onPressed: () => Get.back(),
        ),
        title: Text(
          'add_driver_title'.tr,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Section 1 external heading: بيانات السائق (Figma 10049:76471)
            Text(
              'driver_info_title'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 10),
            _sectionCard(
              cardBg: cardBg,
              borderColor: subtleBorder,
              isDark: isDark,
              children: [
                _inputField(
                  label: 'driver_name_label'.tr,
                  controller: _nameController,
                  hint: 'driver_name_hint'.tr,
                  inputFill: inputFill,
                  textDark: textDark,
                  textSub: textSub,
                ),
                const SizedBox(height: 14),
                _inputField(
                  label: 'driver_phone_label'.tr,
                  controller: _phoneController,
                  hint: 'driver_phone_hint'.tr,
                  keyboardType: TextInputType.phone,
                  inputFill: inputFill,
                  textDark: textDark,
                  textSub: textSub,
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Section 2 external heading: بيانات المركبة (Figma 10049:76471 / 10052:92397)
            Text(
              'driver_vehicle_info_title'.tr,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 10),
            _sectionCard(
              cardBg: cardBg,
              borderColor: subtleBorder,
              isDark: isDark,
              children: [
                // Q1: المركبة ملكه أم ملك شركة؟
                _questionTitle('driver_q_ownership'.tr, textDark),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _choicePill(
                        label: 'driver_ownership_personal'.tr,
                        selected: _vehicleOwnership == 'personal',
                        onTap: () => setState(() => _vehicleOwnership = 'personal'),
                        isDark: isDark,
                        textDark: textDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _choicePill(
                        label: 'driver_ownership_company'.tr,
                        selected: _vehicleOwnership == 'company',
                        onTap: () => setState(() => _vehicleOwnership = 'company'),
                        isDark: isDark,
                        textDark: textDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Q2: يعمل لحسابه أم موظف في شركة؟
                _questionTitle('driver_q_work_nature'.tr, textDark),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _choicePill(
                        label: 'driver_work_self'.tr,
                        selected: _workNature == 'self_employed',
                        onTap: () => setState(() => _workNature = 'self_employed'),
                        isDark: isDark,
                        textDark: textDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _choicePill(
                        label: 'driver_work_company'.tr,
                        selected: _workNature == 'company_employee',
                        onTap: () => setState(() {
                          _workNature = 'company_employee';
                          _classification ??= 'company_off_duty';
                        }),
                        isDark: isDark,
                        textDark: textDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Q3: تصنيف السائق (Vertical radio list)
                _questionTitle('driver_classification_label'.tr, textDark),
                const SizedBox(height: 8),
                _radioRow(
                  label: 'driver_class_independent'.tr,
                  selected: _classification == 'independent',
                  onTap: () => setState(() => _classification = 'independent'),
                  isDark: isDark,
                  textDark: textDark,
                ),
                _radioRow(
                  label: 'driver_class_company_off_duty'.tr,
                  selected: _classification == 'company_off_duty',
                  onTap: () => setState(() => _classification = 'company_off_duty'),
                  isDark: isDark,
                  textDark: textDark,
                ),
                _radioRow(
                  label: 'driver_class_marketer_only'.tr,
                  selected: _classification == 'marketer_only',
                  onTap: () => setState(() => _classification = 'marketer_only'),
                  isDark: isDark,
                  textDark: textDark,
                ),
                const SizedBox(height: 16),

                // Q4: نوع المركبة (Vertical radio list)
                _questionTitle('driver_vehicle_type_label'.tr, textDark),
                const SizedBox(height: 8),
                _radioRow(
                  label: 'vehicle_bicycle'.tr,
                  selected: _vehicleType == 'bicycle',
                  onTap: () => setState(() => _vehicleType = 'bicycle'),
                  isDark: isDark,
                  textDark: textDark,
                ),
                _radioRow(
                  label: 'vehicle_motorcycle'.tr,
                  selected: _vehicleType == 'motorcycle',
                  onTap: () => setState(() => _vehicleType = 'motorcycle'),
                  isDark: isDark,
                  textDark: textDark,
                ),
                _radioRow(
                  label: 'vehicle_car'.tr,
                  selected: _vehicleType == 'car',
                  onTap: () => setState(() => _vehicleType = 'car'),
                  isDark: isDark,
                  textDark: textDark,
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 3. WhatsApp Consent Banner (Figma 10049:76471 / 10052:92397)
            InkWell(
              onTap: () => setState(() => _whatsappConsent = !_whatsappConsent),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _whatsappConsent
                      ? (isDark ? const Color(0xFF143326) : const Color(0xFFEBFEEB))
                      : inputFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    SvgPicture.asset(
                      _whatsappConsent
                          ? 'assets/image/figma_freelance_marketer/checkbox_on.svg'
                          : 'assets/image/figma_freelance_marketer/checkbox_off.svg',
                      width: 22,
                      height: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'driver_whatsapp_consent_label'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: textDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 4. Primary Save CTA (gray when incomplete, green when ready)
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: (_submitting || !_canSubmit) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _brandGreen,
                  disabledBackgroundColor: isDark ? const Color(0xFF2C3240) : const Color(0xFFDCDFE3),
                  disabledForegroundColor: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        (_workNature == 'company_employee' || _classification == 'company_off_duty')
                            ? 'driver_save_and_next_company'.tr
                            : 'driver_save_btn'.tr,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _canSubmit
                              ? Colors.white
                              : (isDark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563)),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 0.8),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _questionTitle(String text, Color textDark) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: textDark,
      ),
    );
  }

  Widget _choicePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
    required Color textDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? const Color(0xFF143326) : const Color(0xFFEBFEEB))
              : (isDark ? const Color(0xFF252B37) : const Color(0xFFF6F5F8)),
          borderRadius: BorderRadius.circular(8),
          border: selected
              ? Border.all(color: _brandGreen.withValues(alpha: 0.65), width: 1)
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? (isDark ? const Color(0xFF4ADE80) : _brandGreen) : textDark,
          ),
        ),
      ),
    );
  }

  Widget _radioRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
    required Color textDark,
  }) {
    final ringColor = selected
        ? (isDark ? Colors.white : _darkText)
        : (isDark ? const Color(0xFF4B5563) : const Color(0xFFD1D5DB));
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: textDark,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: ringColor,
                  width: selected ? 5.5 : 4.0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputField({
    required String label,
    required TextEditingController controller,
    required String hint,
    required Color inputFill,
    required Color textDark,
    required Color textSub,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: textDark,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: inputFill,
            borderRadius: BorderRadius.circular(10),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: TextStyle(fontFamily: 'Tajawal', fontSize: 13.5, color: textDark),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(fontFamily: 'Tajawal', fontSize: 13, color: textSub),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
  }
}
