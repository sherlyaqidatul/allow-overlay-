import 'dart:io';
import 'package:android_intent_plus/android_intent.dart';
import 'package:app_settings/app_settings.dart';
import 'package:bg_servis/services/app_monitoring.dart';
import 'package:bg_servis/services/app_session.dart';
import 'package:bg_servis/utils/icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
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
  String _selectedFilter = 'today';
  final Map<String, AppInfo?> _appCache = {};

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _listenToServiceCommands();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _listenToServiceCommands() {
    final service = FlutterBackgroundService();

    service.on('showOverlay').listen((event) async {
      if (event != null && event is Map) {
        try {
          final appName = event['appName'] as String;
          final minutes = event['minutes'] as int;
          final packageName = event['packageName'] as String;

          print('Main app received showOverlay command');
          print('App: $appName, Minutes: $minutes');

          await _showOverlayFromMainApp(appName, minutes, packageName);
        } catch (e) {
          print('Error handling showOverlay command: $e');
        }
      }
    });
  }

  Future<void> _testOverlayDiagnosis() async {
    print('\n🔬 === OVERLAY DIAGNOSIS START ===\n');

    try {
      // Test 1: Permission
      print('Test 1: Checking permission...');
      final hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      print('✅ Permission: $hasPermission');

      if (!hasPermission) {
        print('❌ No permission - requesting...');
        final result = await FlutterOverlayWindow.requestPermission();
        print('Permission result: $result');
        return;
      }

      // Test 2: Close existing
      print('\nTest 2: Closing existing overlay...');
      try {
        final wasActive = await FlutterOverlayWindow.isActive();
        print('Was active: $wasActive');
        if (wasActive) {
          await FlutterOverlayWindow.closeOverlay();
          await Future.delayed(const Duration(milliseconds: 500));
        }
      } catch (e) {
        print('Close error (OK if not active): $e');
      }

      // Test 3: Share data BEFORE showing
      print('\nTest 3: Sharing data...');
      final testData = {
        'appName': 'TEST APP',
        'minutes': 99,
        'packageName': 'com.test',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };

      await FlutterOverlayWindow.shareData(testData);
      print('✅ Data shared: $testData');

      // Wait a bit
      await Future.delayed(const Duration(milliseconds: 300));

      // Test 4: Show overlay with MINIMAL params
      print('\nTest 4: Showing overlay...');
      try {
        await FlutterOverlayWindow.showOverlay();
        print('✅ showOverlay() completed without error');
      } catch (e, stack) {
        print('❌ showOverlay() threw error: $e');
        print('Stack: $stack');
        return;
      }

      // Test 5: Check if active (multiple attempts)
      print('\nTest 5: Checking if overlay became active...');
      bool becameActive = false;

      for (int i = 1; i <= 15; i++) {
        await Future.delayed(const Duration(milliseconds: 500));

        try {
          final isActive = await FlutterOverlayWindow.isActive();
          print('Attempt $i/15: isActive = $isActive');

          if (isActive) {
            becameActive = true;
            print('✅ Overlay is ACTIVE!');
            break;
          }
        } catch (e) {
          print('Attempt $i/15: Error checking - $e');
        }
      }

      if (!becameActive) {
        print('\n❌ OVERLAY NEVER BECAME ACTIVE');
        print('This means the overlay isolate is not starting.');
        print('\nPossible causes:');
        print('1. Entry point not registered correctly');
        print('2. Crash in overlay isolate (check logcat)');
        print('3. Missing @pragma annotation');
        print('4. AndroidManifest.xml meta-data issue');
      } else {
        print('\n✅ SUCCESS! Overlay is working!');

        // Re-send data
        await Future.delayed(const Duration(milliseconds: 300));
        await FlutterOverlayWindow.shareData(testData);
        print('✅ Data re-sent');
      }
    } catch (e, stack) {
      print('\n💥 FATAL ERROR: $e');
      print('Stack: $stack');
    }

    print('\n🔬 === OVERLAY DIAGNOSIS END ===\n');
  }

  Future<void> _showOverlayFromMainApp(
    String appName,
    int minutes,
    String packageName,
  ) async {
    try {
      print('Showing overlay from main app...');

      final hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      if (!hasPermission) {
        print('No overlay permission');
        return;
      }

      try {
        final isActive = await FlutterOverlayWindow.isActive();
        if (isActive) {
          await FlutterOverlayWindow.closeOverlay();
          await Future.delayed(const Duration(milliseconds: 300));
        }
      } catch (e) {
        print('Error closing existing overlay: $e');
      }

      await FlutterOverlayWindow.showOverlay(
        enableDrag: false,
        alignment: OverlayAlignment.center,
      );
      print('showOverlay dipanggil');

      bool active = false;
      for (int i = 0; i < 5; i++) {
        await Future.delayed(const Duration(milliseconds: 400));
        active = await FlutterOverlayWindow.isActive();
        if (active) break;
      }

      if (!active) {
        print(' Overlay gagal aktif');
        return;
      }

      print('Overlay aktif, mengirim data...');

      await FlutterOverlayWindow.shareData({
        'appName': appName,
        'minutes': minutes.toString(),
        'packageName': packageName,
        'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
      });

      print('✅ Data terkirim ke overlay');
    } catch (e, stack) {
      print('Error showing overlay from main app: $e');
      print('Stack: $stack');
    }
  }

  // FUNGSI TEST OVERLAY
  Future<void> _testOverlay() async {
    try {
      print('🧪 === TESTING OVERLAY ===');

      final hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      print('Permission: $hasPermission');

      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Overlay permission belum diberikan!'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Close existing overlay
      try {
        final isActive = await FlutterOverlayWindow.isActive();
        if (isActive) {
          await FlutterOverlayWindow.closeOverlay();
          await Future.delayed(const Duration(milliseconds: 500));
        }
      } catch (e) {
        print('Error closing: $e');
      }

      // Share data first
      print('Sharing test data...');
      await FlutterOverlayWindow.shareData({
        'appName': 'Test App',
        'minutes': '5',
        'packageName': 'com.test.app',
        'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
      });

      // Show overlay
      print('Showing overlay...');
      await FlutterOverlayWindow.showOverlay(enableDrag: false);

      // Verify
      await Future.delayed(const Duration(milliseconds: 1000));

      bool verified = false;
      for (int i = 1; i <= 3; i++) {
        final isActive = await FlutterOverlayWindow.isActive();
        print('Check $i: isActive = $isActive');
        if (isActive) {
          verified = true;
          break;
        }
        await Future.delayed(const Duration(milliseconds: 500));
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              verified
                  ? '✅ Overlay berhasil ditampilkan!'
                  : '❌ Overlay gagal ditampilkan',
            ),
            backgroundColor: verified ? Colors.green : Colors.orange,
          ),
        );
      }

      print('Test result: ${verified ? "SUCCESS" : "FAILED"}');
    } catch (e, stack) {
      print('Test error: $e');
      print('Stack: $stack');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _checkPermissions() async {
    setState(() => _isLoading = true);

    if (Platform.isAndroid) {
      bool usageGranted = await UsageStats.checkUsagePermission() ?? false;
      if (!usageGranted) {
        print('Usage permission not granted. Requesting...');
        if (mounted) {
          await showDialog(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Izin Diperlukan'),
              content: const Text(
                'Aplikasi memerlukan izin "Usage Access" untuk memantau aktivitas aplikasi. '
                'Silakan aktifkan izin ini di pengaturan.',
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    await UsageStats.grantUsagePermission();
                    await Future.delayed(const Duration(seconds: 2));
                    _checkPermissions();
                  },
                  child: const Text('Buka Pengaturan'),
                ),
              ],
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      bool overlayGranted =
          await AppMonitoringService.checkAndCacheOverlayPermission();

      if (!overlayGranted) {
        print('Overlay permission not granted. Requesting...');
        if (mounted) {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => AlertDialog(
              title: const Text('Izin Tampilan Diperlukan'),
              content: const Text(
                'Aplikasi memerlukan izin "Display over other apps" '
                'agar dapat menampilkan pengingat di atas aplikasi lain.',
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    await AppMonitoringService.requestOverlayPermission();
                    await Future.delayed(const Duration(seconds: 2));
                    _checkPermissions();
                  },
                  child: const Text('Buka Pengaturan'),
                ),
              ],
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }
      if (Platform.isAndroid) {
        const intent = AndroidIntent(
          action: 'android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS',
          data: 'package:com.example.bg_servis',
        );
        await intent.launch();
      }
      print('Semua izin diberikan, memulai service...');
      await AppMonitoringService.initializeService();

      final service = FlutterBackgroundService();
      service.startService();

      setState(() {
        _permissionGranted = true;
      });

      await _loadSessions();

      setState(() => _isLoading = false);
    }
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

    if (!_permissionGranted) {
      return _buildPermissionScreen();
    }

    int totalMinutes = 0;
    Set<String> uniqueApps = {};
    for (var s in _sessions) {
      totalMinutes += s.durationMinutes;
      uniqueApps.add(s.appName);
    }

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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      _buildFilterChip('Hari Ini', 'today'),
                      const SizedBox(width: 8),
                      _buildFilterChip('Semua', 'all'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _testOverlayDiagnosis,
        backgroundColor: Colors.black,
        icon: const Icon(Icons.bug_report, color: Colors.white),
        label: const Text(
          'Test Overlay',
          style: TextStyle(color: Colors.white),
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
                  Text(
                    Platform.isIOS
                        ? 'Aplikasi perlu izin tertentu. Silakan aktifkan di Settings > App Permissions.'
                        : 'Aplikasi perlu akses Usage Stats untuk mencatat aplikasi yang Anda buka.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _openUsageSettings,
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
        int index = sessions.indexOf(session);
        return Card(
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: () =>
                _showAppDetail(context, session.packageName, session.appName),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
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
                        Text(
                          '${session.durationMinutes} menit',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(
                      Icons.settings_outlined,
                      color: Colors.black,
                    ),
                    tooltip: 'Buka app settings',
                    onPressed: () async {
                      try {
                        final intent = AndroidIntent(
                          action:
                              'android.settings.APPLICATION_DETAILS_SETTINGS',
                          data: 'package:${session.packageName}',
                        );
                        await intent.launch();
                      } catch (e) {
                        debugPrint('Gagal buka app settings: $e');

                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Gagal membuka settings untuk ${session.appName}',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    ],
  );

  void _showAppDetail(
    BuildContext context,
    String packageName,
    String appName,
  ) async {
    List<AppSessionLog> allSessions;
    if (_selectedFilter == 'today') {
      allSessions = await AppSessionDatabase.instance.getTodaySessions();
    } else {
      allSessions = await AppSessionDatabase.instance.getAllSessions(
        limit: 100,
      );
    }

    final sessions = allSessions
        .where((s) => s.packageName == packageName)
        .toList();
    if (sessions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Belum ada data detail untuk $appName")),
      );
      return;
    }
    sessions.sort((a, b) => a.openTime.compareTo(b.openTime));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final height = MediaQuery.of(sheetContext).size.height * 0.6;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "${sessions.length} sesi penggunaan",
                  style: const TextStyle(color: Colors.grey),
                ),
                const Divider(),
                SizedBox(
                  height: height,
                  child: ListView.separated(
                    itemCount: sessions.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final s = sessions[i];
                      return ListTile(
                        leading: const Icon(
                          Icons.access_time,
                          color: Colors.blue,
                        ),
                        title: Text(
                          "${_formatTime(s.openTime)} - ${s.closeTime != null ? _formatTime(s.closeTime!) : "..."}",
                        ),
                        subtitle: Text("${s.durationMinutes} menit"),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
