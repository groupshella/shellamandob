import 'package:flutter/material.dart';
import 'package:get/get.dart';

enum StorePipelineStep {
  notMet('لم تتم المقابلة', Color(0xFF6B7280), Icons.person_off_outlined),
  presented('تم تقديم شلة', Color(0xFF3B82F6), Icons.campaign_outlined),
  interested('مهتم', Color(0xFF10B981), Icons.thumb_up_alt_outlined),
  gracePeriod('طلب مهلة', Color(0xFFF59E0B), Icons.hourglass_top_rounded),
  negotiating('تفاوض', Color(0xFF8B5CF6), Icons.handshake_outlined),
  contractSigned('تم توقيع العقد', Color(0xFF30913F), Icons.verified_outlined),
  rejected('رفض', Color(0xFFEF4444), Icons.cancel_outlined),
  notQualified('غير مؤهل', Color(0xFF9CA3AF), Icons.block_outlined);

  final String label;
  final Color color;
  final IconData icon;

  const StorePipelineStep(this.label, this.color, this.icon);

  /// Canonical snake_case value stored by the backend (e.g. contract_signed).
  String get apiValue =>
      name.replaceAllMapped(RegExp(r'[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  /// Accepts both the canonical snake_case value and the legacy camelCase
  /// enum name that older app builds used to store.
  static StorePipelineStep fromApi(String? value, {StorePipelineStep fallback = StorePipelineStep.notMet}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return fallback;
    for (final s in StorePipelineStep.values) {
      if (s.apiValue == v || s.name == v) return s;
    }
    return fallback;
  }

  String get localizedLabel {
    switch (this) {
      case StorePipelineStep.notMet:
        return 'pipeline_not_met'.tr;
      case StorePipelineStep.presented:
        return 'pipeline_presented'.tr;
      case StorePipelineStep.interested:
        return 'pipeline_interested'.tr;
      case StorePipelineStep.gracePeriod:
        return 'pipeline_grace_period'.tr;
      case StorePipelineStep.negotiating:
        return 'pipeline_negotiating'.tr;
      case StorePipelineStep.contractSigned:
        return 'pipeline_contract_signed'.tr;
      case StorePipelineStep.rejected:
        return 'pipeline_rejected'.tr;
      case StorePipelineStep.notQualified:
        return 'pipeline_not_qualified'.tr;
    }
  }
}

enum StoreVisitStatus {
  scheduled('مجدول', Color(0xFF3B82F6)),
  inProgress('قيد الزيارة', Color(0xFFF59E0B)),
  completed('مكتملة', Color(0xFF30913F)),
  followUp('متابعة مطلوبة', Color(0xFF8B5CF6));

  final String title;
  final Color color;

  const StoreVisitStatus(this.title, this.color);

  String get localizedTitle {
    switch (this) {
      case StoreVisitStatus.scheduled:
        return 'status_scheduled'.tr;
      case StoreVisitStatus.inProgress:
        return 'status_in_progress'.tr;
      case StoreVisitStatus.completed:
        return 'status_completed'.tr;
      case StoreVisitStatus.followUp:
        return 'status_follow_up'.tr;
    }
  }
}

class StoreVisitModel {
  final String id;
  final String storeName;
  final String managerName;
  final String? decisionMakerName;
  final String? decisionMakerPhone;
  final String? decisionMakerBestTime; // morning, noon, afternoon, evening
  final String? interviewedPersonRole; // worker, cashier, branch_manager, other
  final String phone;
  final int? storeId;
  final String? interestStatus; // حالة الاهتمام: طلب مهلة, مهتم, مهتم جدًا, يحتاج متابعة, غير مهتم
  final int openingsCount; // عدد الفتحات
  final String crNumber; // رقم السجل التجاري
  final bool crRefused; // التاجر رفض تقديم السجل التجاري
  final String? crRefusedReason; // سبب رفض تقديم السجل
  final String? visitNotes; // ما قاله المسؤول خلال الزيارة
  final bool contactRefused; // التاجر رفض تقديم بيانات التواصل
  final String address;
  final double? latitude;
  final double? longitude;
  final int? routeId;
  final int? routeSequence;
  final String category;
  final double distanceKm;
  final String timeSlot;
  final StorePipelineStep pipelineStep;
  final StoreVisitStatus visitStatus;
  final bool isQualifiedOutcome; // زيارة ناجحة ومكتملة الشروط
  final String? frontImagePath; // صورة واجهة المحل
  final String? insideImagePath; // صورة من داخل المحل
  final DateTime? nextFollowUpDate; // الموعد القادم
  final String? nextFollowUpCommitments; // الالتزامات المطلوبة
  final String? obstaclesNotes; // المعوقات والمشاكل
  final String? closingReason; // خيار الإغلاق
  final String? closingReasonOtherDetails; // تفاصيل أخرى للإدارة العليا
  final String? confidentialNotes; // التقرير السري للمشرف
  final String? contractSignaturePath;
  final bool onboardingCompleted;
  final int durationMinutes;
  final bool isExtended;
  final int extendedMinutes;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String visitType; // 'first_time' | 'follow_up'
  final String? selectedPromo;

  const StoreVisitModel({
    required this.id,
    required this.storeName,
    required this.managerName,
    this.decisionMakerName,
    this.decisionMakerPhone,
    this.decisionMakerBestTime,
    this.interviewedPersonRole,
    required this.phone,
    this.storeId,
    this.interestStatus,
    this.openingsCount = 1,
    this.crNumber = '',
    this.crRefused = false,
    this.crRefusedReason,
    this.visitNotes,
    this.contactRefused = false,
    required this.address,
    this.latitude,
    this.longitude,
    this.routeId,
    this.routeSequence,
    required this.category,
    this.distanceKm = 0.5,
    required this.timeSlot,
    this.pipelineStep = StorePipelineStep.notMet,
    this.visitStatus = StoreVisitStatus.scheduled,
    this.isQualifiedOutcome = false,
    this.frontImagePath,
    this.insideImagePath,
    this.nextFollowUpDate,
    this.nextFollowUpCommitments,
    this.obstaclesNotes,
    this.closingReason,
    this.closingReasonOtherDetails,
    this.confidentialNotes,
    this.contractSignaturePath,
    this.onboardingCompleted = false,
    this.durationMinutes = 0,
    this.isExtended = false,
    this.extendedMinutes = 0,
    this.startedAt,
    this.completedAt,
    this.visitType = 'first_time',
    this.selectedPromo,
  });

  bool get isFollowUpVisit => visitType == 'follow_up' || visitStatus == StoreVisitStatus.followUp;

  StoreVisitModel copyWith({
    String? id,
    String? storeName,
    String? managerName,
    String? decisionMakerName,
    String? decisionMakerPhone,
    String? decisionMakerBestTime,
    String? interviewedPersonRole,
    String? phone,
    int? storeId,
    String? interestStatus,
    int? openingsCount,
    String? crNumber,
    bool? crRefused,
    String? crRefusedReason,
    String? visitNotes,
    bool? contactRefused,
    String? address,
    double? latitude,
    double? longitude,
    String? category,
    double? distanceKm,
    String? timeSlot,
    StorePipelineStep? pipelineStep,
    StoreVisitStatus? visitStatus,
    bool? isQualifiedOutcome,
    String? frontImagePath,
    String? insideImagePath,
    DateTime? nextFollowUpDate,
    String? nextFollowUpCommitments,
    String? obstaclesNotes,
    String? closingReason,
    String? closingReasonOtherDetails,
    String? confidentialNotes,
    String? contractSignaturePath,
    bool? onboardingCompleted,
    int? durationMinutes,
    bool? isExtended,
    int? extendedMinutes,
    DateTime? startedAt,
    DateTime? completedAt,
    String? visitType,
    String? selectedPromo,
  }) {
    return StoreVisitModel(
      id: id ?? this.id,
      storeName: storeName ?? this.storeName,
      managerName: managerName ?? this.managerName,
      decisionMakerName: decisionMakerName ?? this.decisionMakerName,
      decisionMakerPhone: decisionMakerPhone ?? this.decisionMakerPhone,
      decisionMakerBestTime: decisionMakerBestTime ?? this.decisionMakerBestTime,
      interviewedPersonRole: interviewedPersonRole ?? this.interviewedPersonRole,
      phone: phone ?? this.phone,
      storeId: storeId ?? this.storeId,
      interestStatus: interestStatus ?? this.interestStatus,
      openingsCount: openingsCount ?? this.openingsCount,
      crNumber: crNumber ?? this.crNumber,
      crRefused: crRefused ?? this.crRefused,
      crRefusedReason: crRefusedReason ?? this.crRefusedReason,
      visitNotes: visitNotes ?? this.visitNotes,
      contactRefused: contactRefused ?? this.contactRefused,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      category: category ?? this.category,
      distanceKm: distanceKm ?? this.distanceKm,
      timeSlot: timeSlot ?? this.timeSlot,
      pipelineStep: pipelineStep ?? this.pipelineStep,
      visitStatus: visitStatus ?? this.visitStatus,
      isQualifiedOutcome: isQualifiedOutcome ?? this.isQualifiedOutcome,
      frontImagePath: frontImagePath ?? this.frontImagePath,
      insideImagePath: insideImagePath ?? this.insideImagePath,
      nextFollowUpDate: nextFollowUpDate ?? this.nextFollowUpDate,
      nextFollowUpCommitments: nextFollowUpCommitments ?? this.nextFollowUpCommitments,
      obstaclesNotes: obstaclesNotes ?? this.obstaclesNotes,
      closingReason: closingReason ?? this.closingReason,
      closingReasonOtherDetails: closingReasonOtherDetails ?? this.closingReasonOtherDetails,
      confidentialNotes: confidentialNotes ?? this.confidentialNotes,
      contractSignaturePath: contractSignaturePath ?? this.contractSignaturePath,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      isExtended: isExtended ?? this.isExtended,
      extendedMinutes: extendedMinutes ?? this.extendedMinutes,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      visitType: visitType ?? this.visitType,
      selectedPromo: selectedPromo ?? this.selectedPromo,
    );
  }

  bool get hasCoordinates => latitude != null && longitude != null;

  String? get googleMapsUrl {
    if (hasCoordinates) {
      return 'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude';
    }
    if (address.isNotEmpty) {
      return 'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(address)}';
    }
    return null;
  }

  /// The server stores the "why not closed" reason as a code (e.g.
  /// waiting_owner_approval); map it to its translated label for display.
  static const Map<String, String> closingReasonKeys = {
    'needs_time': 'reason_needs_time',
    'different_offer': 'reason_custom_offer',
    'waiting_owner_approval': 'reason_waiting_owner',
    'needs_more_details': 'reason_more_details',
    'unsure_about_service': 'reason_unsure_service',
    'currently_busy': 'reason_currently_busy',
    'other': 'reason_other',
  };

  static String localizeReason(String? raw) {
    final v = raw?.trim() ?? '';
    if (v.isEmpty) return '';
    final key = closingReasonKeys[v];
    return key != null ? key.tr : v;
  }

  String get localizedClosingReason => localizeReason(closingReason);

  String get localizedTimeSlot {
    final lang = Get.locale?.languageCode ?? 'ar';
    if (lang == 'ar') {
      return timeSlot;
    }
    return timeSlot
        .replaceAll('ص', 'AM')
        .replaceAll('م', 'PM')
        .split('-')
        .map((s) => s.trim())
        .join(' - ');
  }

  factory StoreVisitModel.fromJson(Map<String, dynamic> json) {
    StoreVisitStatus status = StoreVisitStatus.scheduled;
    final statusStr = json['visit_status']?.toString().toLowerCase() ?? 'scheduled';
    if (statusStr == 'completed') {
      status = StoreVisitStatus.completed;
    } else if (statusStr == 'follow_up' || statusStr == 'followup') {
      status = StoreVisitStatus.followUp;
    } else if (statusStr == 'in_progress' || statusStr == 'inprogress') {
      status = StoreVisitStatus.inProgress;
    }

    final StorePipelineStep step = StorePipelineStep.fromApi(json['pipeline_step']?.toString());

    if (step == StorePipelineStep.contractSigned && statusStr != 'in_progress' && statusStr != 'inprogress') {
      status = StoreVisitStatus.completed;
    }

    return StoreVisitModel(
      id: json['id']?.toString() ?? '',
      storeName: json['store_name']?.toString() ?? '',
      managerName: json['manager_name']?.toString() ?? '',
      decisionMakerName: json['decision_maker_name']?.toString(),
      decisionMakerPhone: json['decision_maker_phone']?.toString(),
      decisionMakerBestTime: json['decision_maker_best_time']?.toString(),
      interviewedPersonRole: json['interviewed_person_role']?.toString(),
      phone: json['phone']?.toString() ?? '',
      storeId: json['store_id'] != null
          ? int.tryParse(json['store_id'].toString())
          : int.tryParse(json['id']?.toString() ?? ''),
      interestStatus: json['interest_status']?.toString() ?? 'مهتم جدًا',
      openingsCount: int.tryParse('${json['openings_count']}') ?? 1,
      crNumber: json['cr_number']?.toString() ?? '',
      crRefused: json['cr_refused'] == true || '${json['cr_refused']}' == '1',
      crRefusedReason: json['cr_refused_reason']?.toString(),
      visitNotes: json['visit_notes']?.toString(),
      contactRefused: json['contact_refused'] == true || json['contact_refused']?.toString() == '1',
      address: json['address']?.toString() ?? '',
      latitude: json['latitude'] != null ? double.tryParse('${json['latitude']}') : null,
      longitude: json['longitude'] != null ? double.tryParse('${json['longitude']}') : null,
      routeId: json['route_id'] != null ? int.tryParse('${json['route_id']}') : null,
      routeSequence: json['route_sequence'] != null ? int.tryParse('${json['route_sequence']}') : null,
      category: json['category']?.toString() ?? '',
      distanceKm: double.tryParse('${json['distance_km']}') ?? 0.5,
      timeSlot: json['time_slot']?.toString() ?? '',
      pipelineStep: step,
      visitStatus: status,
      isQualifiedOutcome: step == StorePipelineStep.contractSigned ||
          json['is_qualified'] == 1 ||
          json['is_qualified'] == true,
      frontImagePath: json['front_image']?.toString(),
      insideImagePath: json['inside_image']?.toString(),
      nextFollowUpDate: step == StorePipelineStep.contractSigned
          ? null
          : (json['next_follow_up_date'] != null
              ? DateTime.tryParse('${json['next_follow_up_date']}')
              : null),
      nextFollowUpCommitments: json['next_follow_up_commitments']?.toString(),
      obstaclesNotes: json['obstacles_notes']?.toString(),
      closingReason: json['closing_reason']?.toString(),
      closingReasonOtherDetails: json['closing_reason_other_details']?.toString(),
      confidentialNotes: json['confidential_notes']?.toString(),
      contractSignaturePath: json['contract_signature_path']?.toString(),
      durationMinutes: int.tryParse('${json['duration_minutes']}') ?? 0,
      isExtended: json['is_extended'] == 1 ||
          json['is_extended'] == true ||
          step == StorePipelineStep.negotiating ||
          step == StorePipelineStep.contractSigned,
      extendedMinutes: int.tryParse('${json['extended_minutes']}') ??
          (json['is_extended'] == 1 || json['is_extended'] == true ||
                  step == StorePipelineStep.negotiating ||
                  step == StorePipelineStep.contractSigned
              ? 30
              : 0),
      startedAt: json['started_at'] != null ? DateTime.tryParse('${json['started_at']}') : null,
      completedAt: json['completed_at'] != null ? DateTime.tryParse('${json['completed_at']}') : null,
      visitType: json['visit_type']?.toString() ??
          (status == StoreVisitStatus.followUp ? 'follow_up' : 'first_time'),
      selectedPromo: json['selected_promo']?.toString(),
    );
  }
}
