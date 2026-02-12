import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart'; // 引入缓存
import 'workout_page.dart';
import 'notification_helper.dart';
import 'database_helper.dart';
import 'report_page.dart';
import 'history_page.dart'; // 引入历史页

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await NotificationHelper.init();
  runApp(const MyGymApp());
}

class MyGymApp extends StatelessWidget {
  const MyGymApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '极简健身',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: Colors.black, primaryColor: Colors.blueAccent, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<String> muscleGroups = ['胸', '背', '肩', '手臂', '腿'];
  final Set<String> selectedMuscles = {};

  @override
  void initState() {
    super.initState();
    // 🔥 启动时检查是否有未完成的训练
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkDraft());
  }

  Future<void> _checkDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final String? draftJson = prefs.getString('workout_draft');
    final String? musclesJson = prefs.getString('draft_muscles');

    if (draftJson != null && musclesJson != null) {
      // 发现草稿，弹窗提示
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text('发现未完成的训练', style: TextStyle(color: Colors.white)),
          content: const Text('是否恢复上次意外退出的进度？', style: TextStyle(color: Colors.grey)),
          actions: [
            TextButton(
              onPressed: () {
                prefs.remove('workout_draft'); // 用户选择放弃
                Navigator.pop(context);
              },
              child: const Text('放弃'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _restoreWorkout(draftJson, musclesJson);
              },
              child: const Text('恢复', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }
  }

  void _restoreWorkout(String draftJson, String musclesJson) {
    // 解析数据
    List<dynamic> list = jsonDecode(draftJson);
    List<PendingRecord> records = list.map((e) => PendingRecord.fromJson(e)).toList();
    
    List<dynamic> musclesList = jsonDecode(musclesJson);
    Set<String> muscles = musclesList.map((e) => e.toString()).toSet();

    // 跳转并传递数据
    Navigator.push(
      context,
      MaterialPageRoute(builder: (c) => WorkoutPage(targetMuscles: muscles, restoreData: records)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('今天练哪里？'),
        backgroundColor: Colors.black,
        centerTitle: true,
        actions: [
          // 🔥 历史记录入口
          IconButton(
            icon: const Icon(Icons.history, color: Colors.white),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (c) => const HistoryPage())),
          ),
          IconButton(
            icon: const Icon(Icons.show_chart, color: Colors.blueAccent),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (c) => const ReportPage())),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart, color: Colors.white),
            onPressed: _showStatsDialog,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                itemCount: muscleGroups.length,
                itemBuilder: (context, index) {
                  final muscle = muscleGroups[index];
                  final isSelected = selectedMuscles.contains(muscle);
                  return GestureDetector(
                    onTap: () => setState(() => isSelected ? selectedMuscles.remove(muscle) : selectedMuscles.add(muscle)),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(color: isSelected ? Colors.blueAccent : Colors.grey[900], borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(muscle, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          FutureBuilder<Map<String, int>>(
                            future: DatabaseHelper.instance.getStats(muscle),
                            builder: (c, s) => Text(s.hasData ? '本月: ${s.data!['month']}次' : '...', style: const TextStyle(color: Colors.grey)),
                          )
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton(
                onPressed: selectedMuscles.isEmpty ? null : () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (c) => WorkoutPage(targetMuscles: selectedMuscles)));
                  setState(() {});
                },
                child: const Text('进入训练', style: TextStyle(fontSize: 20)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showStatsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: const Text('详细统计', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: muscleGroups.map((m) => FutureBuilder<Map<String, int>>(
            future: DatabaseHelper.instance.getStats(m),
            builder: (c, s) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(m, style: const TextStyle(color: Colors.white)), Text(s.hasData ? '${s.data!['month']} / ${s.data!['total']}' : '...', style: const TextStyle(color: Colors.grey))])),
          )).toList(),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭'))],
      ),
    );
  }
}