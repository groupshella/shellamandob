import 'package:flutter/foundation.dart';
import 'package:sixam_mart/features/notification/domain/models/notification_model.dart';
import 'package:sixam_mart/helper/date_converter.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/notification/domain/service/notification_service_interface.dart';
import 'package:sixam_mart/services/notification_popup_service.dart';
import 'package:sixam_mart/common/utils/app_logger.dart';

class NotificationController extends GetxController implements GetxService {
  final NotificationServiceInterface notificationServiceInterface;
  NotificationController({required this.notificationServiceInterface});

  List<NotificationModel>? _notificationList;
  List<NotificationModel>? get notificationList => _notificationList;

  bool _hasNotification = false;
  bool get hasNotification => _hasNotification;
  bool _hasError = false;
  bool get hasError => _hasError;

  // Task 1: Reactive unread notification signal
  final RxBool hasUnread = false.obs;
  final RxInt unreadCount = 0.obs;

  int _computeUnreadCount(List<NotificationModel> list) {
    final int seenCount = getSeenNotificationCount() ?? 0;
    final int baseUnread = (list.length - seenCount).clamp(0, list.length);
    if (baseUnread == 0) return 0;
    final seenIds = getSeenNotificationIdList() ?? const <int>[];
    int count = 0;
    for (int i = 0; i < baseUnread; i++) {
      final id = list[i].id;
      if (id == null || !seenIds.contains(id)) {
        count++;
      }
    }
    return count;
  }

  void _syncUnreadState() {
    final list = _notificationList ?? const <NotificationModel>[];
    final count = _computeUnreadCount(list);
    unreadCount.value = count;
    hasUnread.value = count > 0;
    _hasNotification = count > 0;
  }

  Future<int> getNotificationList(bool reload) async {
    if (_notificationList == null || reload) {
      try {
        _hasError = false;
        final List<NotificationModel>? notificationList =
            await notificationServiceInterface.getNotificationList();

        if (kDebugMode) {
          appLogger.debug(
              '[NotificationController] fetched count=${notificationList?.length ?? -1}');
        }

        if (notificationList != null) {
          _notificationList = [];
          _notificationList!.addAll(notificationList);
          _notificationList!.sort((a, b) {
            return DateConverter.isoStringToLocalDate(a.updatedAt!).compareTo(
              DateConverter.isoStringToLocalDate(b.updatedAt!),
            );
          });
          final Iterable<NotificationModel> iterable =
              _notificationList!.reversed;
          _notificationList = iterable.toList();
          _syncUnreadState();
          if (kDebugMode) {
            appLogger.debug(
                '[NotificationController] hasUnread=${hasUnread.value} unreadCount=${unreadCount.value} count=${_notificationList!.length} seen=${getSeenNotificationCount() ?? 0}');
          }
        } else {
          _notificationList = <NotificationModel>[];
          _hasNotification = false;
          hasUnread.value = false;
          unreadCount.value = 0;
          if (kDebugMode) {
            appLogger.warning(
                '[NotificationController] notificationList is null, using empty list');
          }
        }
      } catch (e) {
        _hasError = true;
        _notificationList = <NotificationModel>[];
        _hasNotification = false;
        hasUnread.value = false;
        unreadCount.value = 0;
        if (kDebugMode) {
          appLogger.error(
              '[NotificationController] getNotificationList failed: $e', e);
        }
      } finally {
        update();
      }
    }

    return _notificationList?.length ?? 0;
  }

  void saveSeenNotificationCount(int count) {
    notificationServiceInterface.saveSeenNotificationCount(count);
    _syncUnreadState();
  }

  int? getSeenNotificationCount() {
    return notificationServiceInterface.getSeenNotificationCount();
  }

  void clearNotification() {
    _notificationList = null;
    unreadCount.value = 0;
    hasUnread.value = false;
  }

  List<int>? getSeenNotificationIdList() {
    return notificationServiceInterface.getNotificationIdList();
  }

  void addSeenNotificationId(int id) {
    final List<int> idList = [];
    idList.addAll(notificationServiceInterface.getNotificationIdList());
    if (!idList.contains(id)) {
      idList.add(id);
      notificationServiceInterface.addSeenNotificationIdList(idList);
    }
    _syncUnreadState();
    update();
  }

  void markNotificationAsRead(NotificationModel model) {
    final id = model.id;
    if (id != null) {
      addSeenNotificationId(id);
    }
  }

  void saveLatestNotificationForPopup(NotificationModel notification) {
    try {
      NotificationPopupService.saveNotificationForPopup(notification);
      if (kDebugMode) {
        appLogger.debug(
            '[NotificationController] Saved notification for popup: ${notification.data?.title}');
      }
    } catch (e) {
      if (kDebugMode) {
        appLogger.error(
            '[NotificationController] Error saving popup notification: $e', e);
      }
    }
  }

  Future<void> checkAndShowNotificationPopup() async {
    try {
      await NotificationPopupService.checkAndShowNotificationPopup();
    } catch (e) {
      if (kDebugMode) {
        appLogger.error(
            '[NotificationController] Error checking popup notification: $e', e);
      }
    }
  }

  void clearNotificationPopup() {
    try {
      NotificationPopupService.clearNotificationPopup();
      if (kDebugMode) {
        appLogger.debug('[NotificationController] Cleared popup notification');
      }
    } catch (e) {
      if (kDebugMode) {
        appLogger.error(
            '[NotificationController] Error clearing popup notification: $e', e);
      }
    }
  }

  bool hasPendingNotificationPopup() {
    try {
      return NotificationPopupService.hasPendingNotificationPopup();
    } catch (e) {
      if (kDebugMode) {
        appLogger.error(
            '[NotificationController] Error checking pending popup notification: $e', e);
      }
      return false;
    }
  }

  NotificationModel? getLatestNotificationForPopup() {
    try {
      return NotificationPopupService.getLatestNotificationForPopup();
    } catch (e) {
      if (kDebugMode) {
        appLogger.error(
            '[NotificationController] Error getting latest popup notification: $e', e);
      }
      return null;
    }
  }

  Future<void> processNewNotifications() async {
    try {
      await getNotificationList(true);

      if (_notificationList != null && _notificationList!.isNotEmpty) {
        final NotificationModel latestNotification = _notificationList!.first;
        saveLatestNotificationForPopup(latestNotification);

        if (kDebugMode) {
          appLogger.info(
              '[NotificationController] Processed ${_notificationList!.length} notifications, latest: ${latestNotification.data?.title}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        appLogger.error(
            '[NotificationController] Error processing notifications: $e', e);
      }
    }
  }
}
