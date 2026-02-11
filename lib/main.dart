import 'dart:io'; // 1. 引入系统判断库
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'; // 2. 引入电脑版驱动
import 'workout_page.dart';
import 'notification_helper.dart';
import 'database_helper.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔥 核心修复：如果是 Windows/Linux，初始化数据库驱动
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // 尝试初始化通知
  try {
    await NotificationHelper.init();
  } catch (e) {
    print('⚠️ 电脑端跳过通知初始化: $e');
  }

  runApp(const MyGymApp());
}

class MyGymApp extends StatelessWidget {
  const MyGymApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '极简健身',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        primaryColor: Colors.blueAccent,
        useMaterial3: true,
      ),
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('今天练哪里？', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart, color: Colors.white),
            onPressed: _showStatsDialog,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '选择目标肌群',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: muscleGroups.length,
                itemBuilder: (context, index) {
                  final muscle = muscleGroups[index];
                  final isSelected = selectedMuscles.contains(muscle);

                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          selectedMuscles.remove(muscle);
                        } else {
                          selectedMuscles.add(muscle);
                        }
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.blueAccent : Colors.grey[900],
                        borderRadius: BorderRadius.circular(12),
                        border: isSelected ? Border.all(color: Colors.white, width: 2) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            muscle,
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                          FutureBuilder<Map<String, int>>(
                            future: DatabaseHelper.instance.getStats(muscle),
                            builder: (context, snapshot) {
                              if (!snapshot.hasData) {
                                return const Text('...', style: TextStyle(color: Colors.grey));
                              }
                              final monthCount = snapshot.data!['month'];
                              final totalCount = snapshot.data!['total'];

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    isSelected ? '已选择' : '本月: $monthCount 次',
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : Colors.grey,
                                      fontSize: 14,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                  if (!isSelected)
                                    Text(
                                      '总共: $totalCount 次',
                                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                                    ),
                                ],
                              );
                            },
                          ),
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
                onPressed: selectedMuscles.isEmpty
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => WorkoutPage(
                                targetMuscles: selectedMuscles),
                          ),
                        );
                        setState(() {});
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: Colors.grey[800],
                ),
                child: const Text(
                  '进入训练',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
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
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text('详细统计', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: muscleGroups.map((muscle) {
              return FutureBuilder<Map<String, int>>(
                future: DatabaseHelper.instance.getStats(muscle),
                builder: (context, snapshot) {
                  final statsText = snapshot.hasData 
                      ? '本月 ${snapshot.data!['month']} / 总计 ${snapshot.data!['total']}'
                      : '加载中...';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(muscle, style: const TextStyle(color: Colors.white, fontSize: 16)),
                        Text(statsText, style: const TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                },
              );
            }).toList(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }
}