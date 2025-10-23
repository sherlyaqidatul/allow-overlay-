import 'package:flutter/material.dart';
import '../models/app_session_log.dart';
import '../services/app_session.dart';

class AppSessionDetailScreen extends StatefulWidget {
  final String packageName;
  final String appName;

  const AppSessionDetailScreen({
    super.key,
    required this.packageName,
    required this.appName,
  });

  @override
  State<AppSessionDetailScreen> createState() => _AppSessionDetailScreenState();
}

class _AppSessionDetailScreenState extends State<AppSessionDetailScreen> {
  late Future<List<AppSessionLog>> _sessionsFuture;

  @override
  void initState() {
    super.initState();
    _sessionsFuture = AppSessionDatabase.instance.getSessionsByPackage(
      widget.packageName,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.appName),
        backgroundColor: Colors.blueAccent,
      ),
      body: FutureBuilder<List<AppSessionLog>>(
        future: _sessionsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('Belum ada data penggunaan.'));
          }

          final sessions = snapshot.data!;
          return ListView.builder(
            itemCount: sessions.length,
            itemBuilder: (context, index) {
              final session = sessions[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: Colors.white,
                child: ListTile(
                  leading: const Icon(Icons.access_time, color: Colors.blue),
                  title: Text(
                    "${_formatTime(session.openTime)} - ${_formatTime(session.closeTime)}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text("Durasi: ${session.durationMinutes} menit"),
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _formatTime(DateTime? time) {
    if (time == null) return "-";
    return "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
  }
}
