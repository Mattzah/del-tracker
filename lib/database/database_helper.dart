import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/shift_entry.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._();
  static Database? _db;

  DatabaseHelper._();

  Future<Database> get _database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final path = join(await getDatabasesPath(), 'del_tracker.db');
    return openDatabase(
      path,
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int _) async {
    await db.execute('''
      CREATE TABLE shifts (
        trip_id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        start_odometer INTEGER NOT NULL,
        end_odometer INTEGER NOT NULL,
        distance_kms INTEGER NOT NULL,
        purpose TEXT NOT NULL,
        destination_description TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Drop the updated_at column by rebuilding the table without it.
      await db.execute('''
        CREATE TABLE shifts_new (
          trip_id TEXT PRIMARY KEY,
          date TEXT NOT NULL,
          start_time TEXT NOT NULL,
          end_time TEXT NOT NULL,
          start_odometer INTEGER NOT NULL,
          end_odometer INTEGER NOT NULL,
          distance_kms INTEGER NOT NULL,
          purpose TEXT NOT NULL,
          destination_description TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        INSERT INTO shifts_new
          SELECT trip_id, date, start_time, end_time,
                 start_odometer, end_odometer, distance_kms,
                 purpose, destination_description, created_at
          FROM shifts
      ''');
      await db.execute('DROP TABLE shifts');
      await db.execute('ALTER TABLE shifts_new RENAME TO shifts');
    }
  }

  Future<void> insertShift(ShiftEntry shift) async {
    final db = await _database;
    await db.insert('shifts', shift.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<ShiftEntry>> getAllShifts() async {
    final db = await _database;
    final rows =
        await db.query('shifts', orderBy: 'date DESC, start_time DESC');
    return rows.map(ShiftEntry.fromMap).toList();
  }

  Future<int> getTotalBusinessKms() async {
    final db = await _database;
    final result = await db.rawQuery(
        'SELECT COALESCE(SUM(distance_kms), 0) AS total FROM shifts');
    return (result.first['total'] as int?) ?? 0;
  }

  Future<void> replaceAllShifts(List<ShiftEntry> shifts) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('shifts');
      for (final shift in shifts) {
        await txn.insert('shifts', shift.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }
}
