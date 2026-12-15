import 'dart:typed_data';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import '../models/jadwal.dart';
import 'tugas_service.dart';

class AlarmService {
  static final AlarmService instance = AlarmService._init();
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  AlarmService._init();

  Future<void> init() async {
    tz.initializeTimeZones();
    try {
      final timeZoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneInfo.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    }

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) async {
        if (response.id != null) {
          await flutterLocalNotificationsPlugin.cancel(id: response.id!);
        }
      },
    );

    final androidPlugin = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();
  }

  AndroidNotificationDetails _alarmDetails() {
    return AndroidNotificationDetails(
      'kanal_alarm_absen_v3',
      'Alarm Absensi Kuliah',
      channelDescription: 'Alarm pengingat sesi absensi kuliah',
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      sound: const UriAndroidNotificationSound(
          'content://settings/system/alarm_alert'),
      enableVibration: true,
      fullScreenIntent: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      additionalFlags: Int32List.fromList(<int>[4]),
    );
  }

  AndroidNotificationDetails _infoKelasDetails() {
    return const AndroidNotificationDetails(
      'kanal_info_kelas_v1',
      'Info Perubahan Kelas & Tugas',
      channelDescription:
          'Notifikasi real-time kelas libur, reschedule, dan tugas kuliah baru',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
  }

  int _hariKeAngka(String hari) {
    switch (hari) {
      case 'Senin':
        return DateTime.monday;
      case 'Selasa':
        return DateTime.tuesday;
      case 'Rabu':
        return DateTime.wednesday;
      case 'Kamis':
        return DateTime.thursday;
      case 'Jumat':
        return DateTime.friday;
      case 'Sabtu':
        return DateTime.saturday;
      default:
        return DateTime.monday;
    }
  }

  Future<void> jadwalkanAlarmMatkul(
    Jadwal jadwal, {
    bool lewatiHariIni = false,
  }) async {
    if (jadwal.id == null) return;

    final parts = jadwal.jamMulai.split(':');
    final jam = int.parse(parts[0]);
    final menit = int.parse(parts[1]);

    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      jam,
      menit,
    ).subtract(Duration(minutes: jadwal.pengingatMenit));

    int targetWeekday = _hariKeAngka(jadwal.hari);
    while (scheduledDate.weekday != targetWeekday ||
        scheduledDate.isBefore(now) ||
        (lewatiHariIni &&
            scheduledDate.year == now.year &&
            scheduledDate.month == now.month &&
            scheduledDate.day == now.day)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    await flutterLocalNotificationsPlugin.zonedSchedule(
      id: jadwal.id!,
      title: '⏰ Waktunya Absen: ${jadwal.namaMatkul}',
      body:
          'Kelas pukul ${jadwal.jamMulai} di ${jadwal.ruangan}. Tap untuk matikan alarm & absen!',
      scheduledDate: scheduledDate,
      notificationDetails: NotificationDetails(android: _alarmDetails()),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  /// Menjadwalkan alarm otomatis H-1 (24 jam sebelum deadline tugas)
  Future<void> jadwalkanAlarmTugasH1(TugasKuliah tugas) async {
    final now = tz.TZDateTime.now(tz.local);
    final deadlineTz = tz.TZDateTime.from(tugas.deadline, tz.local);

    if (!deadlineTz.isAfter(now)) {
      await batalkanAlarm(tugas.alarmId);
      return;
    }

    // Utama: 24 jam sebelum deadline. Jika sisa waktu kurang dari 24 jam, ingatkan 1 jam sebelum deadline.
    var waktuAlarm = deadlineTz.subtract(const Duration(hours: 24));
    String labelWaktu = 'Besok';

    if (!waktuAlarm.isAfter(now)) {
      waktuAlarm = deadlineTz.subtract(const Duration(hours: 1));
      labelWaktu = '1 Jam Lagi';
    }

    if (!waktuAlarm.isAfter(now)) return;

    final jamStr =
        '${tugas.deadline.hour.toString().padLeft(2, '0')}:${tugas.deadline.minute.toString().padLeft(2, '0')}';

    await flutterLocalNotificationsPlugin.zonedSchedule(
      id: tugas.alarmId,
      title: '📚 Pengingat Tugas ($labelWaktu): ${tugas.namaMatkul}',
      body:
          '${tugas.judul} • Batas kumpul pukul $jamStr WIB. Segera selesaikan!',
      scheduledDate: waktuAlarm,
      notificationDetails: NotificationDetails(android: _alarmDetails()),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  Future<void> tampilkanNotifInfoKelas({
    required String uniqueKey,
    required String title,
    required String body,
  }) async {
    final notifId = 900000 + (uniqueKey.hashCode.abs() % 90000);
    await flutterLocalNotificationsPlugin.show(
      id: notifId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(android: _infoKelasDetails()),
    );
  }

  Future<void> batalkanAlarm(int id) async {
    await flutterLocalNotificationsPlugin.cancel(id: id);
  }

  Future<void> tesNotifikasiSekarang(String namaMatkul, String ruangan) async {
    await flutterLocalNotificationsPlugin.show(
      id: 9999,
      title: '🚨 Segera Absen: $namaMatkul',
      body: 'Ruang: $ruangan. Tap notifikasi ini untuk mematikan bunyi alarm!',
      notificationDetails: NotificationDetails(android: _alarmDetails()),
    );
  }
}