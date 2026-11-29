import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../controllers/store_visits_controller.dart';
import '../models/store_contact_model.dart';
import '../widgets/contact_onboarding_widgets.dart';

/// Every person the specialist added during visits (owner, cashier, driver,
/// marketer...) with their onboarding status, so follow-up continues from the
/// first invite until the person is registered and active.
class MyContactsFollowUpScreen extends StatefulWidget {
  const MyContactsFollowUpScreen({super.key});

  @override
  State<MyContactsFollowUpScreen> createState() => _MyContactsFollowUpScreenState();
}

class _MyContactsFollowUpScreenState extends State<MyContactsFollowUpScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Get.find<StoreVisitsController>().loadMyContacts());
  }

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'\s+'), ''));
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111418) : const Color(0xFFF7F8FA);
    final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final border = isDark ? const Color(0xFF2D333B) : const Color(0xFFE5E7EB);
    final text = isDark ? Colors.white : const Color(0xFF111827);
    final sub = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: text),
        title: Text('my_contacts_follow_up'.tr,
            style: TextStyle(fontFamily: 'Tajawal', fontSize: 18, fontWeight: FontWeight.w700, color: text)),
        actions: [
          IconButton(
            onPressed: () => Get.find<StoreVisitsController>().loadMyContacts(),
            icon: Icon(Icons.refresh_rounded, color: sub),
          ),
        ],
      ),
      body: GetBuilder<StoreVisitsController>(builder: (c) {
        final counts = c.myContactsCounts;
        final items = _filter == 'all'
            ? c.myContacts
            : c.myContacts.where((x) => x.onboardingStatus == _filter).toList();
        final filters = ['all', 'new', 'invited', 'registered', 'active'];

        return RefreshIndicator(
          color: _primaryGreen,
          onRefresh: c.loadMyContacts,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('my_contacts_follow_up_hint'.tr,
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 12.5, color: sub)),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((f) {
                    final selected = _filter == f;
                    final label = f == 'all' ? 'filter_all_contacts'.tr : 'onboarding_status_$f'.tr;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        selected: selected,
                        onSelected: (_) => setState(() => _filter = f),
                        label: Text('$label (${counts[f] ?? (f == 'all' ? c.myContacts.length : 0)})',
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : text,
                            )),
                        selectedColor: _primaryGreen,
                        backgroundColor: cardBg,
                        side: BorderSide(color: selected ? _primaryGreen : border),
                        showCheckmark: false,
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              if (c.isLoadingMyContacts && c.myContacts.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator(color: _primaryGreen)),
                )
              else if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Column(children: [
                    Icon(Icons.contacts_outlined, size: 40, color: sub),
                    const SizedBox(height: 8),
                    Text('my_contacts_empty'.tr, style: TextStyle(fontFamily: 'Tajawal', color: sub)),
                  ]),
                )
              else
                ...items.map((x) => _contactCard(c, x, isDark, cardBg, border, text, sub)),
            ],
          ),
        );
      }),
    );
  }

  Widget _contactCard(StoreVisitsController c, StoreContactModel x, bool isDark, Color cardBg, Color border,
      Color text, Color sub) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(x.name,
                    style: TextStyle(fontFamily: 'Tajawal', fontSize: 14.5, fontWeight: FontWeight.w800, color: text)),
              ),
              Text('role_${x.role}'.tr, style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: sub)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [if ((x.visitStoreName ?? '').isNotEmpty) x.visitStoreName!, x.phone].join(' • '),
            style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: sub),
          ),
          const SizedBox(height: 8),
          ContactOnboardingInfo(contact: x, isDark: isDark),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _call(x.phone),
                  icon: const Icon(Icons.phone_outlined, size: 17, color: _primaryGreen),
                  label: Text('call_phone_action'.tr,
                      style: const TextStyle(fontFamily: 'Tajawal', fontSize: 12.5, color: _primaryGreen)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: _primaryGreen),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: x.onboardingStatus == 'active' ? null : () => c.sendRoleInvite(x),
                  icon: Icon(x.inviteCount > 0 ? Icons.replay_rounded : Icons.send_rounded,
                      size: 17, color: Colors.white),
                  label: Text(
                    (x.onboardingStatus == 'active'
                            ? 'onboarding_status_active'
                            : (x.inviteCount > 0 ? 'resend_invite_whatsapp' : 'send_invite_whatsapp'))
                        .tr,
                    style: const TextStyle(
                        fontFamily: 'Tajawal', fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    disabledBackgroundColor: isDark ? const Color(0xFF374151) : const Color(0xFFD1D5DB),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
