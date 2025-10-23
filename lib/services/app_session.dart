import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/app_session_log.dart';

class AppSessionDatabase {
  static final AppSessionDatabase instance = AppSessionDatabase._init();
  static Database? _database;

  AppSessionDatabase._init();

  //Getter Database
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('app_sessions.db');
    return _database!;
  }

  //Inisialisasi Database
  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  //Tabel Database
  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE app_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        packageName TEXT NOT NULL,
        appName TEXT NOT NULL,
        openTime INTEGER NOT NULL,
        closeTime INTEGER,
        durationMinutes INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_open_time ON app_sessions(openTime DESC)',
    );
  }

  //Menyimpan Data Session
  Future<int> insertSession(AppSessionLog session) async {
    final db = await database;
    return await db.insert('app_sessions', session.toMap());
  }

  //Check Mendapatkan Hari ini Berapa Session
  Future<List<AppSessionLog>> getTodaySessions() async {
    final db = await database;
    final today = DateTime.now();
    final startOfDay = DateTime(
      today.year,
      today.month,
      today.day,
    ).millisecondsSinceEpoch;

    final maps = await db.query(
      'app_sessions',
      where: 'openTime >= ?',
      whereArgs: [startOfDay],
      orderBy: 'openTime DESC',
      limit: 200,
    );

    return maps.map((map) => AppSessionLog.fromMap(map)).toList();
  }

  //Mendapatkan Semua Session
  Future<List<AppSessionLog>> getAllSessions({int limit = 100}) async {
    final db = await database;
    final maps = await db.query(
      'app_sessions',
      orderBy: 'openTime DESC',
      limit: limit,
    );
    return maps.map((map) => AppSessionLog.fromMap(map)).toList();
  }

  Future<List<AppSessionLog>> getSessionsByPackage(String packageName) async {
    final db = await database;
    final result = await db.query(
      'app_sessions', // ✅ sesuai dengan nama tabel di _createDB
      where: 'packageName = ?',
      whereArgs: [packageName],
      orderBy: 'openTime DESC',
    );
    return result.map((e) => AppSessionLog.fromMap(e)).toList();
  }

  //Menghapus Data Lama
  Future<void> cleanOldData() async {
    final db = await database;
    final thirtyDaysAgo = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    await db.delete(
      'app_sessions',
      where: 'openTime < ?',
      whereArgs: [thirtyDaysAgo],
    );
  }
}
