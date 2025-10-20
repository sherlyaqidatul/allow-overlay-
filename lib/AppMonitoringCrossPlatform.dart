import 'dart:async';
import 'dart:io';
import 'package:bg_servis/services/app_monitoring.dart';
import 'package:bg_servis/services/app_session.dart';
import 'package:flutter/material.dart';
import 'package:app_usage/app_usage.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:installed_apps/app_info.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:usage_stats/usage_stats.dart';
import '../models/app_session_log.dart';

class AppMonitoringCrossPlatform {
  static final AppMonitoringCrossPlatform _instance =
      AppMonitoringCrossPlatform._internal();
  factory AppMonitoringCrossPlatform() => _instance;
  AppMonitoringCrossPlatform._internal();
  bool _permissionGranted = false;
  String _selectedFilter = 'today';
  final Map<String, AppInfo?> _appCache = {};

  Timer? _monitoringTimer;
  DateTime _lastCheck = DateTime.now();

  // Initialize monitoring based on platform
  Future<void> initialize() async {
    if (Platform.isIOS) {
      await _initializeIOS();
    } else if (Platform.isAndroid) {
      await _initializeAndroid();
    }
  }

  // iOS Implementation
  Future<void> _initializeIOS() async {
    debugPrint('🍎 Initializing iOS monitoring');

    // iOS: Manual check setiap app dibuka atau periodic
    _monitoringTimer = Timer.periodic(
      const Duration(minutes: 5),
      (timer) => _checkAppUsageIOS(),
    );
  }

  Future<void> _checkAppUsageIOS() async {
    try {
      DateTime now = DateTime.now();
      DateTime startDate = _lastCheck;

      // Get app usage dari iOS
      List<AppUsageInfo> infos = await AppUsage().getAppUsage(startDate, now);

      for (var info in infos) {
        // Skip jika durasi terlalu pendek
        if (info.usage.inMinutes < 1) continue;

        final session = AppSessionLog(
          packageName: info.packageName,
          appName: info.appName,
          openTime: startDate,
          closeTime: now,
          durationMinutes: info.usage.inMinutes,
        );

        await AppSessionDatabase.instance.insertSession(session);
        debugPrint(
          '📱 iOS: Logged ${info.appName} - ${info.usage.inMinutes} min',
        );
      }

      _lastCheck = now;
    } catch (e) {
      debugPrint('❌ Error checking iOS app usage: $e');
    }
  }

  Future<void> _loadSessions() async {
    try {
      List<AppSessionLog> sessions;
      if (_selectedFilter == 'today') {
        sessions = await AppSessionDatabase.instance.getTodaySessions();
      } else {
        sessions = await AppSessionDatabase.instance.getAllSessions(limit: 100);
      }

      for (var session in sessions) {
        if (!_appCache.containsKey(session.packageName)) {
          try {
            AppInfo? app = await InstalledApps.getAppInfo(
              session.packageName,
              null,
            );
            _appCache[session.packageName] = app;
          } catch (e) {
            _appCache[session.packageName] = null;
            print('Failed to get app info for ${session.packageName}: $e');
          }
        }
      }
    } catch (e) {
      print('Error loading sessions: $e');
    }
  }

  // Android Implementation (gunakan code lama Anda)
  Future<void> _initializeAndroid() async {
    debugPrint('🤖 Initializing Android monitoring');

    if (Platform.isAndroid) {
      _permissionGranted = await UsageStats.checkUsagePermission() ?? false;
      if (_permissionGranted) {
        await AppMonitoringService.initializeService();
        final service = FlutterBackgroundService();
        service.startService();
        await _loadSessions();
      }
    } else if (Platform.isIOS) {
      _permissionGranted = false; // dianggap belum diizinkan
    }
  }

  // Manual check - bisa dipanggil dari UI
  Future<void> manualCheck() async {
    if (Platform.isIOS) {
      await _checkAppUsageIOS();
    }
  }

  // Stop monitoring
  void dispose() {
    _monitoringTimer?.cancel();
  }
}
