import 'dart:io';
import 'package:android_intent_plus/android_intent.dart';
import 'package:app_settings/app_settings.dart';
import 'package:bg_servis/services/app_monitoring.dart';
import 'package:bg_servis/services/app_session.dart';
import 'package:bg_servis/utils/icon.dart';
import 'package:flutter/material.dart';
import 'package:usage_stats/usage_stats.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:installed_apps/app_info.dart';
import 'package:intl/intl.dart';
import 'models/app_session_log.dart';

class AppLoggerScreen extends StatefulWidget {
  const AppLoggerScreen({super.key});

  @override
  State<AppLoggerScreen> createState() => _AppLoggerScreenState();
}

class _AppLoggerScreenState extends State<AppLoggerScreen> {
  List<AppSessionLog> _sessions = [];
  bool _isLoading = true;
  bool _permissionGranted = false;
  bool _overlayPermissionGranted = false;
  String _selectedFilter = 'today';
  final Map<String, AppInfo?> _appCache = {};

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    setState(() => _isLoading = true);

    if (Platform.isAndroid) {
      _permissionGranted = await UsageStats.checkUsagePermission() ?? false;
      _overlayPermissionGranted =
          await AppMonitoringService.checkOverlayPermission();

      if (_permissionGranted && _overlayPermissionGranted) {
        await AppMonitoringService.initializeService();
        final service = FlutterBackgroundService();
        service.startService();
        await _loadSessions();
      }
    } else if (Platform.isIOS) {
      _permissionGranted = true;
      _overlayPermissionGranted = true;
    }

    setState(() => _isLoading = false);
  }

  Future<void> _openUsageSettings() async {
    if (Platform.isAndroid) {
      const intent = AndroidIntent(
        action: 'android.settings.USAGE_ACCESS_SETTINGS',
      );
      await intent.launch();
    } else if (Platform.isIOS) {
      await AppSettings.openAppSettings();
    }
    await Future.delayed(const Duration(seconds: 2));
    _checkPermissions();
  }

  Future<void> _requestOverlayPermission() async {
    if (Platform.isAndroid) {
      bool? granted = await AppMonitoringService.requestOverlayPermission();
      setState(() => _overlayPermissionGranted = granted);
      if (granted) {
        _checkPermissions();
      }
    }
  }

  // load session dari database
  Future<void> _loadSessions() async {
    try {
      List<AppSessionLog> sessions;
      if (_selectedFilter == 'today') {
        sessions = await AppSessionDatabase.instance.getTodaySessions();
      } else {
        sessions = await AppSessionDatabase.instance.getAllSessions(limit: 100);
      }

      // Cache app info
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

      // 🔥 Gabungkan durasi berdasarkan packageName
      final Map<String, AppSessionLog> grouped = {};
      for (var session in sessions) {
        if (grouped.containsKey(session.packageName)) {
          final existing = grouped[session.packageName]!;
          grouped[session.packageName] = AppSessionLog(
            id: existing.id,
            packageName: existing.packageName,
            appName: existing.appName,
            openTime: existing.openTime,
            closeTime: session.closeTime ?? existing.closeTime,
            durationMinutes: existing.durationMinutes + session.durationMinutes,
          );
        } else {
          grouped[session.packageName] = AppSessionLog(
            id: session.id,
            packageName: session.packageName,
            appName: session.appName,
            openTime: session.openTime,
            closeTime: session.closeTime,
            durationMinutes: session.durationMinutes,
          );
        }
      }

      setState(() => _sessions = grouped.values.toList());
    } catch (e) {
      print('Error loading sessions: $e');
    }
  }

  String _formatTime(DateTime time) => DateFormat('HH:mm').format(time);

  String _formatDate(DateTime time) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final date = DateTime(time.year, time.month, time.day);

    if (date == today) return 'Hari ini';
    if (date == yesterday) return 'Kemarin';
    return DateFormat('dd MMM yyyy').format(time);
  }

  Color _getAppColor(int index) {
    List<Color> colors = [
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.red,
      Colors.teal,
      Colors.pink,
      Colors.indigo,
    ];
    return colors[index % colors.length];
  }

  Widget _buildFilterChip(String label, String value) {
    bool isSelected = _selectedFilter == value;
    return GestureDetector(
      onTap: () {
        setState(() => _selectedFilter = value);
        _loadSessions();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha((255 * 0.1).round()),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey.shade700,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Memeriksa permission...'),
            ],
          ),
        ),
      );
    }

    if (!_permissionGranted || !_overlayPermissionGranted) {
      return _buildPermissionScreen();
    }

    // Hitung total durasi dan jumlah aplikasi unik
    int totalMinutes = 0;
    Set<String> uniqueApps = {};
    for (var s in _sessions) {
      totalMinutes += s.durationMinutes;
      uniqueApps.add(s.appName);
    }

    // Kelompokkan data berdasarkan tanggal
    Map<String, List<AppSessionLog>> groupedSessions = {};
    for (var session in _sessions) {
      String dateKey = _formatDate(session.openTime);
      groupedSessions.putIfAbsent(dateKey, () => []).add(session);
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            const SizedBox(height: 16),

            // Filter Chips
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _buildFilterChip('Hari Ini', 'today'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Semua', 'all'),
                ],
              ),
            ),

            const SizedBox(height: 16),

            //Total waktu & jumlah aplikasi
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Waktu Hari Ini',
                      style: TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$totalMinutes menit',
                      style: const TextStyle(
                        color: Colors.blueAccent,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${uniqueApps.length} aplikasi digunakan',
                      style: const TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            //List aktivitas
            Expanded(
              child: _sessions.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: _sessions.length,
                      itemBuilder: (context, index) {
                        final session = _sessions[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Row(
                              children: [
                                buildAppIcon(
                                  _appCache[session.packageName],
                                  _getAppColor(index),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    _appCache[session.packageName]?.name ??
                                        session.appName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getAppColor(
                                      index,
                                    ).withAlpha((255 * 0.1).round()),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    '${session.durationMinutes} min',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _getAppColor(index),
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() => Padding(
    padding: const EdgeInsets.all(20.0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '📱 App Activity',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 4),
            Text('Log', style: TextStyle(color: Colors.grey, fontSize: 14)),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _loadSessions,
          iconSize: 28,
        ),
      ],
    ),
  );

  //Tampilan layar izin iOS/Android
  Widget _buildPermissionScreen() {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Card(
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 80,
                    color: Colors.blue.shade400,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    Platform.isIOS ? 'Permission Required' : 'Izin Diperlukan',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!_permissionGranted) ...[
                    Text(
                      Platform.isIOS
                          ? 'Aplikasi perlu izin tertentu. Silakan aktifkan di Settings > App Permissions.'
                          : 'Aplikasi perlu akses Usage Stats untuk mencatat aplikasi yang Anda buka.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _openUsageSettings,
                      icon: const Icon(Icons.settings),
                      label: const Text('Buka Usage Settings'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 16,
                        ),
                        textStyle: const TextStyle(fontSize: 16),
                      ),
                    ),
                  ],
                  if (_permissionGranted && !_overlayPermissionGranted) ...[
                    Text(
                      'Aplikasi perlu izin "Display over other apps" untuk mendeteksi aplikasi yang berjalan di background secara real-time.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _requestOverlayPermission,
                      icon: const Icon(Icons.layers),
                      label: const Text('Aktifkan Overlay Permission'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 16,
                        ),
                        textStyle: const TextStyle(fontSize: 16),
                        backgroundColor: Colors.orange,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final isIOS = Platform.isIOS;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 16),
          Text(
            'Belum ada aktivitas tercatat',
            style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          Text(
            isIOS
                ? 'Untuk iOS, pastikan izin aplikasi telah diberikan.'
                : 'Tunggu beberapa saat...',
            style: TextStyle(color: Colors.grey.shade500),
          ),
          if (isIOS) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                AppSettings.openAppSettings();
              },
              icon: const Icon(Icons.settings),
              label: const Text('Buka Pengaturan'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSessionGroup(
    String dateKey,
    List<AppSessionLog> sessions,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          dateKey,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
      ),
      ...sessions.map((session) {
        int index = _sessions.indexOf(session);
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                buildAppIcon(
                  _appCache[session.packageName],
                  _getAppColor(index),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _appCache[session.packageName]?.name ?? session.appName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time,
                            size: 14,
                            color: Colors.grey.shade600,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${_formatTime(session.openTime)} - ${session.closeTime != null ? _formatTime(session.closeTime!) : "..."}',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _getAppColor(index).withAlpha((255 * 0.1).round()),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${session.durationMinutes} min',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _getAppColor(index),
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    ],
  );
}
