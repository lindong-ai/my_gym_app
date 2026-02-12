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
    return await openDatabase(
      path, 
      version: 2, 
      onCreate: _createDB, 
      onUpgrade: _onUpgrade
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE records ( 
        id INTEGER PRIMARY KEY AUTOINCREMENT, 
        muscle TEXT, exercise TEXT, weight TEXT, reps TEXT,
        rir INTEGER DEFAULT 0, is_core INTEGER DEFAULT 0, date INTEGER
      )
    ''');
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE records ADD COLUMN rir INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE records ADD COLUMN is_core INTEGER DEFAULT 0');
    }
  }

  Future<void> insertRecord(String muscle, String exercise, String weight, String reps, int rir, bool isCore) async {
    final db = await instance.database;
    await db.insert('records', {
      'muscle': muscle, 'exercise': exercise, 'weight': weight, 'reps': reps,
      'rir': rir, 'is_core': isCore ? 1 : 0, 'date': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // 🔥 新增：删除单条记录
  Future<int> deleteRecord(int id) async {
    final db = await instance.database;
    return await db.delete('records', where: 'id = ?', whereArgs: [id]);
  }

  // 🔥 新增：获取所有历史记录 (最新的在前面)
  Future<List<Map<String, dynamic>>> getAllRecords() async {
    final db = await instance.database;
    return await db.query('records', orderBy: 'date DESC', limit: 100); // 只取最近100条防止卡顿
  }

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

  Future<List<Map<String, dynamic>>> getExerciseTrendData(String exerciseName) async {
    final db = await instance.database;
    final result = await db.query('records', where: 'exercise = ?', whereArgs: [exerciseName], orderBy: 'date ASC');
    return result.map((row) {
      double w = double.tryParse(row['weight'].toString()) ?? 0;
      int r = int.tryParse(row['reps'].toString()) ?? 0;
      int rir = row['rir'] as int? ?? 0;
      double oneRM = w * (1 + (r + rir) / 30.0);
      return {'date': row['date'], 'oneRM': oneRM};
    }).toList();
  }

  Future<List<String>> getCoreExercises() async {
    final db = await instance.database;
    final res = await db.rawQuery("SELECT DISTINCT exercise FROM records WHERE is_core = 1");
    return res.map((e) => e['exercise'] as String).toList();
  }

  Future<Map<String, String>?> getLastLog(String exerciseName) async {
    final db = await instance.database;
    final maps = await db.query('records', columns: ['weight', 'reps'], where: 'exercise = ?', whereArgs: [exerciseName], orderBy: 'date DESC', limit: 1);
    return maps.isNotEmpty ? {'weight': maps.first['weight'] as String, 'reps': maps.first['reps'] as String} : null;
  }
  // 🔥 [新增] 获取上次练某个部位时的所有动作列表
  Future<List<String>> getLastWorkoutExercises(String muscle) async {
    final db = await instance.database;
    
    // 1. 先找到该部位最近的一次训练日期 (倒序取第1个)
    final dateResult = await db.rawQuery(
      "SELECT date FROM records WHERE muscle = ? ORDER BY date DESC LIMIT 1",
      [muscle]
    );

    if (dateResult.isEmpty) return []; // 以前没练过，返回空

    int lastDate = dateResult.first['date'] as int;

    // 2. 找到那一天，该部位练过的所有动作 (按 ID 排序保证顺序)
    // 使用 DISTINCT 避免同一个动作出现多次
    final exerciseResult = await db.rawQuery(
      "SELECT DISTINCT exercise FROM records WHERE muscle = ? AND date = ? ORDER BY id ASC",
      [muscle, lastDate]
    );

    return exerciseResult.map((e) => e['exercise'] as String).toList();
  }
}