import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import '../models/store_contact_model.dart';

/// Colours + label for an onboarding status (new / invited / registered / active).
class OnboardingStatusStyle {
  final Color fg;
  final Color bg;
  final IconData icon;
  final String labelKey;
  const OnboardingStatusStyle(this.fg, this.bg, this.icon, this.labelKey);

  static OnboardingStatusStyle of(String status, bool isDark) {
    switch (status) {
      case 'active':
        return OnboardingStatusStyle(
          isDark ? const Color(0xFF86EFAC) : const Color(0xFF166534),
          isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7),
          Icons.verified_rounded,
          'onboarding_status_active',
        );
      case 'registered':
        return OnboardingStatusStyle(
          isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
          isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE),
          Icons.how_to_reg_rounded,
          'onboarding_status_registered',
        );
      case 'invited':
        return OnboardingStatusStyle(
          isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
          isDark ? const Color(0xFF3A2E12) : const Color(0xFFFEF3C7),
          Icons.mark_chat_read_outlined,
          'onboarding_status_invited',
        );
      default:
        return OnboardingStatusStyle(
          isDark ? const Color(0xFFD1D5DB) : const Color(0xFF4B5563),
          isDark ? const Color(0xFF374151) : const Color(0xFFF3F4F6),
          Icons.schedule_send_outlined,
          'onboarding_status_new',
        );
    }
  }
}

class OnboardingStatusChip extends StatelessWidget {
  final String status;
  final bool isDark;
  const OnboardingStatusChip({super.key, required this.status, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final st = OnboardingStatusStyle.of(status, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: st.bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(st.icon, size: 13, color: st.fg),
          const SizedBox(width: 4),
          Text(
            st.labelKey.tr,
            style: TextStyle(fontFamily: 'Tajawal', fontSize: 11, fontWeight: FontWeight.w700, color: st.fg),
          ),
        ],
      ),
    );
  }
}

/// Status chip + "invited N times, last on ..." + what they registered as.
class ContactOnboardingInfo extends StatelessWidget {
  final StoreContactModel contact;
  final bool isDark;
  const ContactOnboardingInfo({super.key, required this.contact, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final sub = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final lines = <String>[];
    if (contact.inviteCount > 0) {
      final when = contact.lastInvitedAt != null
          ? DateFormat('yyyy-MM-dd HH:mm').format(contact.lastInvitedAt!)
          : '-';
      lines.add('invite_sent_times'.trParams({'count': '${contact.inviteCount}', 'date': when}));
    }
    if (contact.registeredAs != null && contact.registeredAs!.isNotEmpty) {
      lines.add('registered_as_label'.trParams({'type': 'registered_as_${contact.registeredAs}'.tr}));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OnboardingStatusChip(status: contact.onboardingStatus, isDark: isDark),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            lines.join('\n'),
            style: TextStyle(fontFamily: 'Tajawal', fontSize: 11.5, color: sub),
          ),
        ),
      ],
    );
  }
}
