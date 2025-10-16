import 'package:android_intent_plus/android_intent.dart';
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
  //State & Variabel
  List<AppSessionLog> _sessions = [];
  bool _isLoading = true;
  bool _permissionGranted = false;
  String _selectedFilter = 'today';
  final Map<String, AppInfo?> _appCache = {};

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  //check premissions
  Future<void> _checkPermissions() async {
    setState(() => _isLoading = true);

    _permissionGranted = await UsageStats.checkUsagePermission() ?? false;

    if (_permissionGranted) {
      await AppMonitoringService.initializeService();
      final service = FlutterBackgroundService();
      service.startService();
      await _loadSessions();
    }

    setState(() => _isLoading = false);
  }

  //load session dari databasee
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

      setState(() => _sessions = sessions);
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
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Memeriksa permission...'),
            ],
          ),
        ),
      );
    }

    if (!_permissionGranted) {
      return _buildPermissionScreen();
    }

    Map<String, List<AppSessionLog>> groupedSessions = {};
    for (var session in _sessions) {
      String dateKey = _formatDate(session.openTime);
      if (!groupedSessions.containsKey(dateKey)) {
        groupedSessions[dateKey] = [];
      }
      groupedSessions[dateKey]!.add(session);
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue.shade50, Colors.purple.shade50],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              const SizedBox(height: 16),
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
              Expanded(
                child: _sessions.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: groupedSessions.length,
                        itemBuilder: (context, groupIndex) {
                          String dateKey = groupedSessions.keys.elementAt(
                            groupIndex,
                          );
                          List<AppSessionLog> sessions =
                              groupedSessions[dateKey]!;
                          return _buildSessionGroup(dateKey, sessions);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                '📱 App Activity',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text('log', style: TextStyle(color: Colors.grey, fontSize: 14)),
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
  }

  Widget _buildPermissionScreen() {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue.shade50, Colors.purple.shade50],
          ),
        ),
        child: Center(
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
                    const Text(
                      'Izin Diperlukan',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Aplikasi perlu akses Usage Stats untuk mencatat aplikasi yang Anda buka.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await _openUsageSettings();
                      },
                      icon: const Icon(Icons.settings),
                      label: const Text('Buka Settings'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 16,
                        ),
                        textStyle: const TextStyle(fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openUsageSettings() async {
    const intent = AndroidIntent(
      action: 'android.settings.USAGE_ACCESS_SETTINGS',
    );
    await intent.launch();
    await Future.delayed(const Duration(seconds: 2));
    _checkPermissions();
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 80, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'Belum ada aktivitas tercatat',
            style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          Text(
            'Tunggu beberapa saat...',
            style: TextStyle(color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionGroup(String dateKey, List<AppSessionLog> sessions) {
    return Column(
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
                          _appCache[session.packageName]?.name ??
                              session.appName,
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
}
