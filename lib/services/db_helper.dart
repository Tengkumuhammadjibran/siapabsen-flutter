import 'dart:async' as async;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/jadwal.dart';

class DbHelper {
  static final DbHelper instance = DbHelper._init();
  static Database? _database;
  final FlutterSecureStorage secureStorage = const FlutterSecureStorage();

  DbHelper._init();

  async.Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('absen_imk.db');
    return _database!;
  }

  async.Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.transaction((txn) async {
            await txn.execute(
                'ALTER TABLE jadwal ADD COLUMN lastAbsenDate TEXT');
            await txn.execute(
                'ALTER TABLE jadwal ADD COLUMN lastAbsenStatus TEXT');
          });
        }
      },
    );
  }

  async.Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE jadwal (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        namaMatkul TEXT NOT NULL,
        dosen TEXT NOT NULL,
        hari TEXT NOT NULL,
        jamMulai TEXT NOT NULL,
        ruangan TEXT NOT NULL,
        pengingatMenit INTEGER NOT NULL,
        isRescheduled INTEGER NOT NULL,
        hadir INTEGER NOT NULL,
        izin INTEGER NOT NULL,
        sakit INTEGER NOT NULL,
        alpha INTEGER NOT NULL,
        lastAbsenDate TEXT,
        lastAbsenStatus TEXT
      )
    ''');
  }

  async.Future<int> insertJadwal(Jadwal jadwal) async {
    final db = await instance.database;
    return await db.insert('jadwal', jadwal.toMap());
  }

  async.Future<List<Jadwal>> getAllJadwal() async {
    final db = await instance.database;
    final result = await db.query('jadwal', orderBy: 'jamMulai ASC');
    return result.map((json) => Jadwal.fromMap(json)).toList();
  }

  async.Future<int> updateJadwal(Jadwal jadwal) async {
    final db = await instance.database;
    return await db.update(
      'jadwal',
      jadwal.toMap(),
      where: 'id = ?',
      whereArgs: [jadwal.id],
    );
  }

  async.Future<int> deleteJadwal(int id) async {
    final db = await instance.database;
    return await db.delete('jadwal', where: 'id = ?', whereArgs: [id]);
  }

  async.Future<void> savePortalConfig(
      String url, String nim, String password) async {
    await secureStorage.write(key: 'portal_url', value: url);
    await secureStorage.write(key: 'portal_nim', value: nim);
    await secureStorage.write(key: 'portal_pass', value: password);
  }

  async.Future<dynamic> getPortalConfig() async {
    final rawUrl = await secureStorage.read(key: 'portal_url');
    final url = (rawUrl == null || rawUrl.trim().isEmpty)
        ? 'https://mahasiswa.unsam.ac.id/simkuliah'
        : rawUrl;
    final nim = await secureStorage.read(key: 'portal_nim') ?? '';
    final pass = await secureStorage.read(key: 'portal_pass') ?? '';
    return {'url': url, 'nim': nim, 'pass': pass};
  }
}
