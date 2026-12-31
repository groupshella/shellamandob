/// Authoritative Saudi IBAN checksum validator (ISO 13616 / MOD-97)
/// and SAMA 2-digit bank-code mapping mirroring backend SaudiIbanValidator.
class SaudiIbanValidator {
  const SaudiIbanValidator._();

  static const Map<String, ({String ar, String en, List<String> aliases})> bankMap = {
    '10': (ar: 'البنك الأهلي السعودي', en: 'Saudi National Bank (SNB)', aliases: ['snb', 'ncb', 'alahli', 'al ahli', 'الأهلي', 'الاهلي']),
    '30': (ar: 'البنك العربي الوطني', en: 'Arab National Bank (ANB)', aliases: ['anb', 'arab national', 'العربي الوطني', 'العربي']),
    '80': (ar: 'مصرف الراجحي', en: 'Al Rajhi Bank', aliases: ['rajhi', 'alrajhi', 'al rajhi', 'الراجحي']),
    '20': (ar: 'بنك الرياض', en: 'Riyad Bank', aliases: ['riyad', 'riyadh', 'الرياض']),
    '05': (ar: 'مصرف الإنماء', en: 'Alinma Bank', aliases: ['alinma', 'al inma', 'الإنماء', 'الانماء']),
    '45': (ar: 'البنك السعودي الأول (SAB)', en: 'Saudi Awwal Bank (SAB)', aliases: ['sab', 'sabb', 'awwal', 'الأول', 'الاول']),
    '15': (ar: 'بنك البلاد', en: 'Bank AlBilad', aliases: ['albilad', 'bilad', 'البلاد']),
    '60': (ar: 'بنك الجزيرة', en: 'Bank AlJazira', aliases: ['aljazira', 'jazira', 'الجزيرة']),
    '55': (ar: 'البنك السعودي الفرنسي', en: 'Banque Saudi Fransi (BSF)', aliases: ['bsf', 'fransi', 'الفرنسي']),
    '65': (ar: 'البنك السعودي للاستثمار', en: 'Saudi Investment Bank (SAIB)', aliases: ['saib', 'investment', 'للاستثمار']),
  };

  static String normalize(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (cleaned.isEmpty) return '';
    return cleaned.startsWith('SA') ? cleaned : 'SA$cleaned';
  }

  static bool isValidSaudiFormat(String raw) {
    final normalized = normalize(raw);
    return RegExp(r'^SA[0-9]{22}$').hasMatch(normalized);
  }

  /// ISO 13616 MOD-97 checksum validation.
  static bool hasValidChecksum(String raw) {
    final normalized = normalize(raw);
    if (!RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$').hasMatch(normalized)) {
      return false;
    }
    final rearranged = normalized.substring(4) + normalized.substring(0, 4);
    final buffer = StringBuffer();
    for (final unit in rearranged.codeUnits) {
      if (unit >= 65 && unit <= 90) {
        buffer.write(unit - 55);
      } else {
        buffer.writeCharCode(unit);
      }
    }
    final digits = buffer.toString();
    var remainder = 0;
    for (var i = 0; i < digits.length; i++) {
      remainder = (remainder * 10 + (digits.codeUnitAt(i) - 48)) % 97;
    }
    return remainder == 1;
  }

  static String? extractBankCode(String raw) {
    final normalized = normalize(raw);
    if (normalized.length < 6 || !normalized.startsWith('SA')) return null;
    final code = normalized.substring(4, 6);
    return RegExp(r'^[0-9]{2}$').hasMatch(code) ? code : null;
  }

  static String? resolveArabicBankName(String raw) {
    final code = extractBankCode(raw);
    if (code == null) return null;
    return bankMap[code]?.ar;
  }

  static bool matchesBankName(String bankCode, String bankName) {
    final entry = bankMap[bankCode];
    if (entry == null) return true;
    final input = bankName.trim().toLowerCase();
    if (input.isEmpty) return false;
    if (entry.ar.toLowerCase() == input || entry.en.toLowerCase() == input) {
      return true;
    }
    for (final alias in entry.aliases) {
      if (input.contains(alias.toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  static bool isBankMismatch(String rawIban, String bankName) {
    final code = extractBankCode(rawIban);
    if (code == null || !bankMap.containsKey(code)) return false;
    if (bankName.trim().isEmpty) return false;
    return !matchesBankName(code, bankName);
  }
}
