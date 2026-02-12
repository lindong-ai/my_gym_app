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

 // 修改前可能没有 timestamp 参数，现在加上
  Future<void> insertRecord(String muscle, String exercise, String weight, String reps, int rir, bool isCore, [int? customDate]) async {
    final db = await instance.database;
    await db.insert('records', {
      'muscle': muscle,
      'exercise': exercise,
      'weight': weight,
      'reps': reps,
      'rir': rir,
      'is_core': isCore ? 1 : 0,
      // 如果传了 customDate 就用它，否则用现在
      'date': customDate ?? DateTime.now().millisecondsSinceEpoch,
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
    
    // 1. 找到该部位最近的一个“日期” (忽略时分秒差异，按天归类)
    // 我们直接找最近的一条记录，取它的日期字符串
    final dateResult = await db.rawQuery(
      "SELECT date FROM records WHERE muscle = ? ORDER BY date DESC LIMIT 1",
      [muscle]
    );

    if (dateResult.isEmpty) return [];
    
    // 获取那条记录的具体时间戳
    int lastTs = dateResult.first['date'] as int;
    
    // 2. 算出那一天的起止范围 (粗略容错，比如前后 12 小时) 
    // 或者更严谨：使用 SQLite 的 strftime 转换
    // 为了兼容 Windows FFI 驱动，我们用 Dart 来做范围判断比较稳妥
    
    // 简单的策略：直接查最近 100 条记录，在内存里找和 lastTs 是同一天的
    final allRecent = await db.query('records', 
      where: 'muscle = ?', 
      whereArgs: [muscle],
      orderBy: 'date DESC',
      limit: 50
    );

    DateTime targetDate = DateTime.fromMillisecondsSinceEpoch(lastTs);
    List<String> exercises = [];

    for (var row in allRecent) {
      DateTime rowDate = DateTime.fromMillisecondsSinceEpoch(row['date'] as int);
      // 如果是同一天 (Year, Month, Day 相同)
      if (rowDate.year == targetDate.year && rowDate.month == targetDate.month && rowDate.day == targetDate.day) {
        String ex = row['exercise'] as String;
        if (!exercises.contains(ex)) {
          exercises.add(ex); // 保持倒序，所以这里加入的是倒序的
        }
      }
    }
    
    // 因为是倒序查的，为了符合训练习惯，我们把列表反转回来（先做的动作排前面）
    return exercises.reversed.toList();
  }
  // 🔥 [新增] 智能组合记忆：根据选中的肌群组合，查找最近一次完全匹配的训练课表
  Future<List<String>> getExercisesByCombination(Set<String> targetMuscles) async {
    final db = await instance.database;
    
    // 取出所有数据（为了性能，取最近 1000 条）
    final allRecords = await db.query('records', orderBy: 'date DESC', limit: 1000);
    
    if (allRecords.isEmpty) return [];

    // 内存分组：按 "yyyy-MM-dd" 分组
    Map<String, Set<String>> dailyMuscles = {};
    Map<String, List<String>> dailyExercises = {};

    for (var row in allRecords) {
      DateTime dt = DateTime.fromMillisecondsSinceEpoch(row['date'] as int);
      String dateKey = "${dt.year}-${dt.month}-${dt.day}"; // 生成日期 Key
      
      String muscle = row['muscle'] as String;
      String exercise = row['exercise'] as String;

      // 初始化
      if (!dailyMuscles.containsKey(dateKey)) {
        dailyMuscles[dateKey] = {};
        dailyExercises[dateKey] = [];
      }

      dailyMuscles[dateKey]!.add(muscle);
      
      // 注意：这里是倒序遍历的，所以动作是倒序进去的
      if (!dailyExercises[dateKey]!.contains(exercise)) {
        dailyExercises[dateKey]!.add(exercise);
      }
    }

    // 遍历每一天，寻找匹配
    for (var dateKey in dailyMuscles.keys) {
      final musclesThatDay = dailyMuscles[dateKey]!;
      
      // 核心比对：集合内容是否一致
      if (musclesThatDay.length == targetMuscles.length && 
          musclesThatDay.containsAll(targetMuscles)) {
        
        // 找到了匹配的那一天！
        // 因为上面是倒序添加的，这里要反转一下恢复正常训练顺序
        return dailyExercises[dateKey]!.reversed.toList();
      }
    }

    return [];
  }
}