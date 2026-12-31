import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/marketer/widgets/sar_currency_widget.dart';

/// Read-only bottom sheet displaying the details of a single marketer withdrawal request.
/// Masks IBAN so sensitive banking data is never exposed in full.
class MarketerWithdrawalDetailsSheet extends StatelessWidget {
  final Map<String, dynamic> withdrawal;

  const MarketerWithdrawalDetailsSheet({
    super.key,
    required this.withdrawal,
  });

  static const Color _primaryGreen = Color(0xFF30913F);
  static const Color _darkText = Color(0xFF111B18);

  static Future<void> show(
    BuildContext context,
    Map<String, dynamic> withdrawal,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MarketerWithdrawalDetailsSheet(withdrawal: withdrawal),
    );
  }

  /// Masks an IBAN preserving only the first 4 and last 4 characters.
  static String maskIban(String? rawIban) {
    if (rawIban == null) return '-';
    final cleaned = rawIban.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (cleaned.isEmpty) return '-';
    if (cleaned.length <= 8) return cleaned;
    final prefix = cleaned.substring(0, 4);
    final suffix = cleaned.substring(cleaned.length - 4);
    return '$prefix **** **** **** $suffix';
  }

  /// Resolves the localized status label from the backend payload.
  static String resolveStatusLabel(Map<String, dynamic> item) {
    final isAr = (Get.locale?.languageCode ?? 'ar') == 'ar';
    final localized = isAr
        ? (item['status_label_ar'] ?? item['request_status_label'])?.toString()
        : (item['status_label_en'] ?? item['status_label_ar'])?.toString();
    if (localized != null && localized.trim().isNotEmpty) {
      return localized.trim();
    }
    return (item['status'] ?? item['request_status'] ?? '-').toString();
  }

  static Color statusColor(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'completed':
      case 'transferred':
      case 'paid':
        return _primaryGreen;
      case 'rejected':
      case 'failed':
      case 'payout_failed':
      case 'canceled':
      case 'cancelled':
      case 'reversed':
      case 'returned':
        return const Color(0xFFE53935);
      case 'approved':
      case 'approved_awaiting_provider':
      case 'processing':
      case 'provider_transferred':
      case 'provider_dispatched':
      case 'awaiting_settlement':
        return const Color(0xFF2563EB);
      case 'requires_reconciliation':
      case 'pending_review':
      case 'pending':
      default:
        return const Color(0xFFD97706);
    }
  }

  String _formatAmount(dynamic raw) {
    final val = double.tryParse('${raw ?? 0}') ?? 0.0;
    return val.toStringAsFixed(val.truncateToDouble() == val ? 0 : 2);
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '';
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return '';
    final dt = DateTime.tryParse(str)?.toLocal();
    if (dt == null) return str;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d  $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final id = withdrawal['id']?.toString() ?? '-';
    final status = (withdrawal['status'] ?? withdrawal['request_status'] ?? '').toString();
    final label = resolveStatusLabel(withdrawal);
    final badgeColor = statusColor(status);
    final amountText = _formatAmount(withdrawal['amount']);
    final bankName = (withdrawal['bank_name'] ?? '').toString().trim();
    final beneficiary = (withdrawal['beneficiary_name'] ?? '').toString().trim();
    final maskedIban = maskIban(withdrawal['iban']?.toString());
    final requestedAt = _formatDate(withdrawal['requested_at'] ?? withdrawal['created_at']);
    final approvedAt = _formatDate(withdrawal['approved_at']);
    final transferredAt = _formatDate(withdrawal['transferred_at']);
    final providerRef = (withdrawal['provider_reference'] ?? '').toString().trim();
    final reason = (withdrawal['rejection_reason'] ?? '').toString().trim();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C2028) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewPadding.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF374151) : const Color(0xFFD1D5DB),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              children: [
                Expanded(
                  child: Text(
                    'withdrawal_details_title'.tr,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : _darkText,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close,
                    color: isDark ? Colors.white70 : const Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Amount + Status Summary Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF121418) : const Color(0xFFF6F5F8),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF2C3240) : const Color(0xFFE5E7EB),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        amountText,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : _darkText,
                        ),
                      ),
                      const SizedBox(width: 6),
                      SarCurrencyWidget(
                        size: 20,
                        color: isDark ? Colors.white : _darkText,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Detail rows
            _buildDetailRow(
              isDark: isDark,
              label: 'withdrawal_request_number'.tr,
              value: '#$id',
            ),
            if (bankName.isNotEmpty)
              _buildDetailRow(
                isDark: isDark,
                label: 'withdrawal_bank'.tr,
                value: bankName,
              ),
            _buildDetailRow(
              isDark: isDark,
              label: 'withdrawal_iban'.tr,
              value: maskedIban,
              forceLtr: true,
            ),
            if (beneficiary.isNotEmpty)
              _buildDetailRow(
                isDark: isDark,
                label: 'withdrawal_beneficiary'.tr,
                value: beneficiary,
              ),
            if (requestedAt.isNotEmpty)
              _buildDetailRow(
                isDark: isDark,
                label: 'withdrawal_requested_at'.tr,
                value: requestedAt,
                forceLtr: true,
              ),
            if (approvedAt.isNotEmpty)
              _buildDetailRow(
                isDark: isDark,
                label: 'withdrawal_approved_at'.tr,
                value: approvedAt,
                forceLtr: true,
              ),
            if (transferredAt.isNotEmpty)
              _buildDetailRow(
                isDark: isDark,
                label: 'withdrawal_transferred_at'.tr,
                value: transferredAt,
                forceLtr: true,
              ),
            if (providerRef.isNotEmpty)
              _buildDetailRow(
                isDark: isDark,
                label: 'withdrawal_provider_ref'.tr,
                value: providerRef,
                forceLtr: true,
              ),
            if (reason.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: isDark ? 0.16 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: badgeColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'withdrawal_reason'.tr,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reason,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: isDark ? Colors.white : _darkText,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required bool isDark,
    required String label,
    required String value,
    bool forceLtr = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: forceLtr
                ? Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : _darkText,
                      ),
                    ),
                  )
                : Text(
                    value,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : _darkText,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
