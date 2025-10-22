import 'dart:async';
import 'package:bg_servis/services/app_session.dart' show AppSessionDatabase;
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:installed_apps/app_info.dart';
import 'package:usage_stats/usage_stats.dart';
import '../models/app_session_log.dart';
import 'package:installed_apps/installed_apps.dart';

//Deklarasi Plugin Notifikasi
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

//Deklarasi Kelas & Variabel
@pragma('vm:entry-point')
class AppMonitoringService {
  static Map<String, DateTime> _lastSeen = {};
  static String? _currentApp;
  static DateTime? _currentAppStartTime;

  //Setup notif dr android
  static Future<void> setupNotificationChannel() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'app_monitoring_channel',
      'App Monitoring Service',
      description: 'Mencatat aktivitas aplikasi di background',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
    );
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  //Check overlay permission
  static Future<bool> checkOverlayPermission() async {
    return await FlutterOverlayWindow.isPermissionGranted();
  }

  //Request overlay permission
  static Future<bool> requestOverlayPermission() async {
    final result = await FlutterOverlayWindow.requestPermission();
    return result ?? false;
  }

  //Inisialisasi Service Background
  static Future<void> initializeService() async {
    final service = FlutterBackgroundService();
    await setupNotificationChannel();

    // Check overlay permission
    bool hasPermission = await checkOverlayPermission();
    if (!hasPermission) {
      print('⚠️ Overlay permission not granted');
    }

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        isForegroundMode: true,
        autoStart: true,
        notificationChannelId: 'app_monitoring_channel',
        initialNotificationTitle: 'App Monitoring',
        initialNotificationContent: 'Mencatat aplikasi yang Anda buka',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: true,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }

  //Fungsi onStart
  @pragma('vm:entry-point')
  static void onStart(ServiceInstance service) async {
    //memastikan binding Flutter siap
    WidgetsFlutterBinding.ensureInitialized();
    await setupNotificationChannel();

    //Setiap 2 detik → cek aplikasi yang sedang digunakan (checkAppUsage).
    Timer.periodic(const Duration(seconds: 2), (timer) async {
      await checkAppUsage();
      await checkCurrentRunningApp();
    });

    //Setiap 24 jam → hapus data lama (cleanOldData) dari database.
    Timer.periodic(const Duration(hours: 24), (timer) async {
      await AppSessionDatabase.instance.cleanOldData();
    });
  }

  //Fungsi iOS Background
  @pragma('vm:entry-point')
  static bool onIosBackground(ServiceInstance service) => true;

  //Check aplikasi yang sedang berjalan di foreground
  static Future<void> checkCurrentRunningApp() async {
    try {
      DateTime now = DateTime.now();
      DateTime fiveSecondsAgo = now.subtract(const Duration(seconds: 5));

      List<UsageInfo> usageStats = await UsageStats.queryUsageStats(
        fiveSecondsAgo,
        now,
      );

      if (usageStats.isEmpty) return;

      // Sort by last time used
      usageStats.sort((a, b) {
        int aTime = int.tryParse(a.lastTimeUsed ?? '0') ?? 0;
        int bTime = int.tryParse(b.lastTimeUsed ?? '0') ?? 0;
        return bTime.compareTo(aTime);
      });

      UsageInfo? mostRecentApp = usageStats.first;
      String? currentPackage = mostRecentApp.packageName;

      if (currentPackage == null || currentPackage == 'unknown') return;

      // Jika aplikasi berbeda dari yang sebelumnya
      if (_currentApp != currentPackage) {
        // Simpan session aplikasi sebelumnya
        if (_currentApp != null && _currentAppStartTime != null) {
          await _saveCurrentSession(now);
        }

        // Mulai session baru
        _currentApp = currentPackage;
        _currentAppStartTime = now;

        String appName = await _getAppName(currentPackage);
        print('📱 Switched to: $appName');
      }
    } catch (e) {
      print('Error checking current running app: $e');
    }
  }

  //Simpan session saat ini
  static Future<void> _saveCurrentSession(DateTime endTime) async {
    if (_currentApp == null || _currentAppStartTime == null) return;

    try {
      int duration = endTime.difference(_currentAppStartTime!).inMinutes;
      if (duration <= 0) return; // Minimal 1 menit

      String appName = await _getAppName(_currentApp!);
      final session = AppSessionLog(
        packageName: _currentApp!,
        appName: appName,
        openTime: _currentAppStartTime!,
        closeTime: endTime,
        durationMinutes: duration,
      );

      await AppSessionDatabase.instance.insertSession(session);
      print('✅ Saved session: $appName ($duration min)');
    } catch (e) {
      print('Error saving current session: $e');
    }
  }

  //Check saat menggunakan aplikasi (metode lama - sebagai backup)
  static Future<void> checkAppUsage() async {
    try {
      DateTime now = DateTime.now();
      DateTime oneMinuteAgo = now.subtract(const Duration(minutes: 1));
      List<UsageInfo> usageStats = await UsageStats.queryUsageStats(
        oneMinuteAgo,
        now,
      );

      for (var info in usageStats) {
        if (info.packageName == null || info.packageName == 'unknown') continue;
        int lastUsed = int.tryParse(info.lastTimeUsed ?? '0') ?? 0;
        if (lastUsed == 0) continue;

        DateTime lastUsedTime = DateTime.fromMillisecondsSinceEpoch(lastUsed);

        if (_lastSeen.containsKey(info.packageName!)) {
          DateTime lastSeenTime = _lastSeen[info.packageName!]!;
          if (lastUsedTime.difference(lastSeenTime).inMinutes >= 2) {
            await _logNewSession(info, lastSeenTime, lastUsedTime);
          }
        }

        _lastSeen[info.packageName!] = lastUsedTime;
      }
    } catch (e) {
      print('Error checking app usage: $e');
    }
  }

  //fungsi ngambil session baru
  static Future<void> _logNewSession(
    UsageInfo info,
    DateTime openTime,
    DateTime closeTime,
  ) async {
    try {
      int duration = closeTime.difference(openTime).inMinutes;
      if (duration <= 0) return;

      String appName = await _getAppName(info.packageName ?? 'unknown');
      final session = AppSessionLog(
        packageName: info.packageName!,
        appName: appName,
        openTime: openTime,
        closeTime: closeTime,
        durationMinutes: duration,
      );
      await AppSessionDatabase.instance.insertSession(session);
      print('📱 Logged: $appName opened at $openTime for $duration min');
    } catch (e) {
      print('Error logging session: $e');
    }
  }

  //fungsi mengambil nama aplikasi
  static Future<String> _getAppName(String packageName) async {
    try {
      AppInfo? app = await InstalledApps.getAppInfo(
        packageName,
        true as BuiltWith?,
      );
      if (app != null && app.name.isNotEmpty) return app.name;
    } catch (_) {}
    return packageName.split('.').last.capitalize();
  }
}

//Extension String
extension StringExtension on String {
  String capitalize() => isEmpty ? '' : this[0].toUpperCase() + substring(1);
}
