class AppSessionLog {
  final int? id;
  final String packageName;
  final String appName;
  final DateTime openTime;
  final DateTime? closeTime;
  final int durationMinutes;

  AppSessionLog({
    this.id,
    required this.packageName,
    required this.appName,
    required this.openTime,
    this.closeTime,
    required this.durationMinutes,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'packageName': packageName,
      'appName': appName,
      'openTime': openTime.millisecondsSinceEpoch,
      'closeTime': closeTime?.millisecondsSinceEpoch,
      'durationMinutes': durationMinutes,
    };
  }

  factory AppSessionLog.fromMap(Map<String, dynamic> map) {
    return AppSessionLog(
      id: map['id'],
      packageName: map['packageName'],
      appName: map['appName'],
      openTime: DateTime.fromMillisecondsSinceEpoch(map['openTime']),
      closeTime: map['closeTime'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['closeTime'])
          : null,
      durationMinutes: map['durationMinutes'],
    );
  }
}
