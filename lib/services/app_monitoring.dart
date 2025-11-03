import 'dart:async';
import 'package:bg_servis/overlay_entry_point.dart';
import 'package:bg_servis/services/app_session.dart' show AppSessionDatabase;
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:installed_apps/app_info.dart';
import 'package:usage_stats/usage_stats.dart';
import '../models/app_session_log.dart';
import 'package:installed_apps/installed_apps.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
class AppMonitoringService {
  static const String _systemUiPackage = 'com.android.systemui';
  static const int _reminderDurationMinutes = 2;

  static final Map<String, DateTime> _appStartTimes = {};
  static final Map<String, bool> _popupShown = {};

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

  static Future<bool> checkAndCacheOverlayPermission() async {
    try {
      return await FlutterOverlayWindow.isPermissionGranted();
    } catch (e) {
      print('Error checking overlay permission: $e');
      return false;
    }
  }

  static Future<bool> requestOverlayPermission() async {
    try {
      final granted = await FlutterOverlayWindow.isPermissionGranted();
      if (granted) return true;
      final result = await FlutterOverlayWindow.requestPermission();
      return result ?? false;
    } catch (e) {
      print('Error requesting overlay permission: $e');
      return false;
    }
  }

  static Future<void> initializeService() async {
    final service = FlutterBackgroundService();
    await setupNotificationChannel();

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

  @pragma('vm:entry-point')
  static void onStart(ServiceInstance service) async {
    WidgetsFlutterBinding.ensureInitialized();
    await setupNotificationChannel();

    String lastPackage = '';
    DateTime sessionStart = DateTime.now();

    Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        DateTime endDate = DateTime.now();
        DateTime startDate = endDate.subtract(const Duration(minutes: 1));

        List<UsageInfo> usageStats = await UsageStats.queryUsageStats(
          startDate,
          endDate,
        );

        if (usageStats.isEmpty) return;

        usageStats.sort((a, b) {
          int aTime = int.tryParse(a.lastTimeUsed ?? '0') ?? 0;
          int bTime = int.tryParse(b.lastTimeUsed ?? '0') ?? 0;
          return bTime.compareTo(aTime);
        });

        UsageInfo? currentApp = usageStats.firstWhere(
          (app) => app.packageName != _systemUiPackage,
          orElse: () => usageStats.first,
        );

        String currentPackage = currentApp.packageName ?? 'unknown';
        if (currentPackage == 'unknown') return;

        if (lastPackage != currentPackage) {
          if (lastPackage.isNotEmpty) {
            await _saveSession(lastPackage, sessionStart, DateTime.now());
          }

          if (lastPackage.isNotEmpty) {
            _appStartTimes.remove(lastPackage);
            _popupShown.remove(lastPackage);
          }

          lastPackage = currentPackage;
          sessionStart = DateTime.now();
          _appStartTimes[currentPackage] = sessionStart;
          _popupShown[currentPackage] = false;

          print('Membuka: $currentPackage');
        } else if (_appStartTimes.containsKey(currentPackage)) {
          final startTime = _appStartTimes[currentPackage]!;
          final duration = DateTime.now().difference(startTime);
          final minutes = duration.inMinutes;

          if (minutes >= _reminderDurationMinutes &&
              !(_popupShown[currentPackage] ?? false)) {
            print('TRIGGER POP-UP!');
            print('Package: $currentPackage');
            print('Duration: $minutes menit');

            _popupShown[currentPackage] = true;

            await _showOverlayReminder(currentPackage, minutes);
          }
        }
      } catch (e) {
        print('Error monitoring: $e');
      }
    });

    Timer.periodic(const Duration(hours: 24), (timer) async {
      await AppSessionDatabase.instance.cleanOldData();
    });
  }

  static Future<void> _showOverlayReminder(
    String packageName,
    int minutes,
  ) async {
    try {
      print('Step 1: Checking overlay status...');

      bool isActive = false;
      try {
        isActive = await FlutterOverlayWindow.isActive();
        print('Current overlay active: $isActive');
      } catch (e) {
        print('Error checking isActive: $e');
      }

      if (isActive) {
        print('Overlay already active, closing first...');
        try {
          await FlutterOverlayWindow.closeOverlay();
          await Future.delayed(const Duration(milliseconds: 500));
        } catch (e) {
          print('Error closing overlay: $e');
        }
      }

      print('Step 2: Checking permission...');
      final hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      print('Permission granted: $hasPermission');

      if (!hasPermission) {
        print('Overlay permission not granted');
        await _showNotificationFallback(packageName, minutes);
        return;
      }

      print('🎯 Step 3: Getting app name...');
      String appName = packageName;
      try {
        final appInfo = await InstalledApps.getAppInfo(packageName, null);
        appName = appInfo?.name ?? packageName;
        print('App name: $appName');
      } catch (e) {
        print('Gagal get app name: $e');
      }

      print('🎯 Step 4: Showing overlay...');
      try {
        final data = {
          'appName': appName,
          'minutes': minutes,
          'packageName': packageName,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };

        print('Sending data first: $data');
        await FlutterOverlayWindow.shareData(data);

        await Future.delayed(const Duration(milliseconds: 200));

        await FlutterOverlayWindow.showOverlay(
          height: WindowSize.matchParent,
          width: WindowSize.matchParent,
          alignment: OverlayAlignment.center,
          enableDrag: false,
        );

        print('showOverlay called');

        bool overlayReady = false;
        for (int i = 0; i < 10; i++) {
          await Future.delayed(const Duration(milliseconds: 500));
          try {
            overlayReady = await FlutterOverlayWindow.isActive();
            print('Check ${i + 1}/10: isActive = $overlayReady');
            if (overlayReady) break;
          } catch (e) {
            print('Error checking active status: $e');
          }
        }

        if (!overlayReady) {
          print('Overlay gagal aktif setelah 5 detik');
          await _showNotificationFallback(packageName, minutes);
          return;
        }

        print('Overlay aktif!');

        await Future.delayed(const Duration(milliseconds: 300));
        await FlutterOverlayWindow.shareData(data);
        print('Data re-sent: $data');
      } catch (e, stack) {
        print('Error calling showOverlay: $e');
        print('Stack: $stack');
        await _showNotificationFallback(packageName, minutes);
        return;
      }

      print('Step 5: Final verification');
      try {
        await Future.delayed(const Duration(milliseconds: 500));
        final isNowActive = await FlutterOverlayWindow.isActive();
        print('Overlay final status: $isNowActive');
      } catch (e) {
        print('Error verifying overlay: $e');
      }
    } catch (e, stackTrace) {
      print('Fatal error in _showOverlayReminder: $e');
      print('Stack trace: $stackTrace');
      await _showNotificationFallback(packageName, minutes);
    }
  }

  static Future<void> _showNotificationFallback(
    String packageName,
    int minutes,
  ) async {
    try {
      String appName = await _getAppName(packageName);

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'reminder_channel',
            'Screen Time Reminder',
            channelDescription: 'Pengingat waktu penggunaan aplikasi',
            importance: Importance.high,
            priority: Priority.high,
            showWhen: true,
          );

      const NotificationDetails details = NotificationDetails(
        android: androidDetails,
      );

      await flutterLocalNotificationsPlugin.show(
        999,
        'Waktu Screen Time',
        'Kamu sudah menggunakan $appName selama $minutes menit',
        details,
      );

      print('Notification fallback sent for $appName');
    } catch (e) {
      print('Error showing notification fallback: $e');
    }
  }

  static Future<void> _saveSession(
    String packageName,
    DateTime start,
    DateTime end,
  ) async {
    try {
      int duration = end.difference(start).inMinutes;
      if (duration <= 0) return;

      String appName = await _getAppName(packageName);
      final session = AppSessionLog(
        packageName: packageName,
        appName: appName,
        openTime: start,
        closeTime: end,
        durationMinutes: duration,
      );

      await AppSessionDatabase.instance.insertSession(session);
      print('Saved session: $appName ($duration min)');
    } catch (e) {
      print('Error saving session: $e');
    }
  }

  static Future<String> _getAppName(String packageName) async {
    try {
      AppInfo? app = await InstalledApps.getAppInfo(packageName, null);
      if (app != null && app.name.isNotEmpty) return app.name;
    } catch (_) {}
    return packageName.split('.').last.capitalize();
  }

  @pragma('vm:entry-point')
  static bool onIosBackground(ServiceInstance service) => true;
}

extension StringExtension on String {
  String capitalize() => isEmpty ? '' : this[0].toUpperCase() + substring(1);
}
