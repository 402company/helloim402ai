import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notifikasi lokal: "jawaban AI selesai".
/// Hanya tampil saat app TIDAK di foreground (lagi ditutup / pindah app),
/// supaya tidak ganggu saat user lagi nungguin di layar chat.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Di-set dari lifecycle app di main.dart.
  bool appInForeground = true;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _plugin.initialize(const InitializationSettings(android: android));
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (_) {
      // Izin ditolak / platform tidak mendukung: senyap saja.
    }
  }

  Future<void> showDone() async {
    if (appInForeground) return;
    try {
      await init();
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        '402Company — jawaban AI selesai',
        'Ketuk untuk membuka dan membaca hasilnya.',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'ai_done',
            '402Company Selesai',
            channelDescription: 'Notifikasi jawaban AI selesai',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {
      // Gagal tampilkan notifikasi tidak boleh ganggu chat.
    }
  }
}
