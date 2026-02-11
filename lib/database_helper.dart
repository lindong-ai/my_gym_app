import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('gym_app.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE records ( 
        id INTEGER PRIMARY KEY AUTOINCREMENT, 
        muscle TEXT, exercise TEXT, weight TEXT, reps TEXT, date INTEGER
      )
    ''');
  }

  Future<void> insertRecord(String muscle, String exercise, String weight, String reps) async {
    final db = await instance.database;
    await db.insert('records', {
      'muscle': muscle, 'exercise': exercise, 'weight': weight, 'reps': reps,
      'date': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // 🔥 统计逻辑：按天去重
  Future<Map<String, int>> getStats(String muscle) async {
    final db = await instance.database;
    final totalResult = await db.rawQuery(
      "SELECT COUNT(DISTINCT strftime('%Y-%m-%d', date / 1000, 'unixepoch', 'localtime')) as count FROM records WHERE muscle = ?", [muscle]
    );
    final now = DateTime.now();
    final startOfMonth = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
    final monthResult = await db.rawQuery(
      "SELECT COUNT(DISTINCT strftime('%Y-%m-%d', date / 1000, 'unixepoch', 'localtime')) as count FROM records WHERE muscle = ? AND date >= ?", [muscle, startOfMonth]
    );
    return {'total': Sqflite.firstIntValue(totalResult) ?? 0, 'month': Sqflite.firstIntValue(monthResult) ?? 0};
  }

  Future<Map<String, String>?> getLastLog(String exerciseName) async {
    final db = await instance.database;
    final maps = await db.query('records', columns: ['weight', 'reps'], where: 'exercise = ?', whereArgs: [exerciseName], orderBy: 'date DESC', limit: 1);
    return maps.isNotEmpty ? {'weight': maps.first['weight'] as String, 'reps': maps.first['reps'] as String} : null;
  }
}