import 'dart:io';
import 'package:android_intent_plus/android_intent.dart';
import 'package:bg_servis/AppMonitoringCrossPlatform.dart';
import 'package:bg_servis/services/app_monitoring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:usage_stats/usage_stats.dart';
import '../models/app_session_log.dart';
import '../services/app_session.dart';

class AppLoggerScreenCrossPlatform extends StatefulWidget {
  const AppLoggerScreenCrossPlatform({super.key});

  @override
  State<AppLoggerScreenCrossPlatform> createState() =>
      _AppLoggerScreenCrossPlatformState();
}

class _AppLoggerScreenCrossPlatformState
    extends State<AppLoggerScreenCrossPlatform> {
  List<AppSessionLog> _sessions = [];
  bool _isLoading = true;
  bool _permissionGranted = false;
  String _selectedFilter = 'today';

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    setState(() => _isLoading = true);

    if (Platform.isIOS) {
      // iOS: Check app tracking permission
      var status = await Permission.appTrackingTransparency.status;

      if (status.isDenied) {
        status = await Permission.appTrackingTransparency.request();
      }

      _permissionGranted = status.isGranted || status.isLimited;

      if (_permissionGranted) {
        await AppMonitoringCrossPlatform().initialize();
        await _loadSessions();
      }
    } else {
      _permissionGranted = await UsageStats.checkUsagePermission() ?? false;

      if (_permissionGranted) {
        await AppMonitoringService.initializeService();
        final service = FlutterBackgroundService();
        service.startService();
        await _loadSessions();
      } else {
        // kalau Android tapi belum diizinkan, biarkan false
        debugPrint('Usage permission belum diberikan');
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _loadSessions() async {
    try {
      List<AppSessionLog> sessions;
      if (_selectedFilter == 'today') {
        sessions = await AppSessionDatabase.instance.getTodaySessions();
      } else {
        sessions = await AppSessionDatabase.instance.getAllSessions(limit: 100);
      }
      setState(() => _sessions = sessions);
    } catch (e) {
      debugPrint('Error loading sessions: $e');
    }
  }

  Future<void> _manualRefresh() async {
    if (Platform.isIOS) {
      setState(() => _isLoading = true);
      await AppMonitoringCrossPlatform().manualCheck();
      await _loadSessions();
      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Data diperbarui'),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      await _loadSessions();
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
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                Platform.isIOS
                    ? 'Memeriksa permission iOS...'
                    : 'Memeriksa permission...',
              ),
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
            children: [
              Row(
                children: [
                  Text(
                    Platform.isIOS ? '🍎' : '🤖',
                    style: const TextStyle(fontSize: 24),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'App Activity',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                Platform.isIOS
                    ? 'Tekan refresh untuk update'
                    : 'Auto monitoring',
                style: const TextStyle(color: Colors.grey, fontSize: 14),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _manualRefresh,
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
                    Text(
                      Platform.isIOS
                          ? 'Aplikasi perlu akses tracking untuk mencatat aplikasi yang Anda buka.'
                          : 'Aplikasi perlu akses Usage Stats untuk mencatat aplikasi yang Anda buka.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton.icon(
                      onPressed: _requestPermission,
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

  Future<void> _requestPermission() async {
    if (Platform.isIOS) {
      await openAppSettings();
    } else {
      // Android: Buka usage settings (gunakan code lama Anda)
    }
    await Future.delayed(const Duration(seconds: 2));
    _checkPermissions();
  }

  Widget _buildEmptyState() {
    final isIOS = Platform.isIOS;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 80, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            isIOS
                ? 'Pemantauan aplikasi tidak tersedia di iOS'
                : 'Belum ada aktivitas tercatat',
            style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            isIOS
                ? 'iOS tidak mengizinkan aplikasi pihak ketiga memantau aplikasi lain.'
                : 'Tunggu beberapa saat...',
            style: TextStyle(color: Colors.grey.shade500),
            textAlign: TextAlign.center,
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
                  CircleAvatar(
                    backgroundColor: _getAppColor(index),
                    child: Text(
                      session.appName[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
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
                      color: _getAppColor(index).withOpacity(0.1),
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
