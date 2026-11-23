import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Serversiz eslatma: telefonning o'zida rejalashtiriladi.
/// subEnd o'zgarganda qayta rejalashtiriladi.
class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(settings);
      _ready = true;
    } catch (e) {
      debugPrint('Notifier.init: $e');
    }
  }

  static Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('Notifier.requestPermission: $e');
    }
  }

  /// Tugashdan [warnDays] kun oldin va tugagan kuni, soat 10:00 da
  static Future<void> reschedule({required DateTime? subEnd, required int warnDays}) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(1);
      await _plugin.cancel(2);
      if (subEnd == null) return;

      DateTime at10(DateTime d) => DateTime(d.year, d.month, d.day, 10);
      final now = DateTime.now();
      final warnAt = at10(subEnd.subtract(Duration(days: warnDays)));
      final endAt = at10(subEnd);

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'sub_reminder',
          'Obuna eslatmalari',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      if (warnAt.isAfter(now)) {
        await _plugin.zonedSchedule(
          1,
          'Obuna tez orada tugaydi',
          'Obunangiz $warnDays kundan keyin tugaydi. Uzaytirishni unutmang.',
          tz.TZDateTime.from(warnAt, tz.UTC),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      if (endAt.isAfter(now)) {
        await _plugin.zonedSchedule(
          2,
          'Obuna bugun tugaydi',
          'Bugun obunangizning oxirgi kuni.',
          tz.TZDateTime.from(endAt, tz.UTC),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Notifier.reschedule: $e');
    }
  }
}
