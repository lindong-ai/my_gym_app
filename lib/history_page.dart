import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'database_helper.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  // key: 日期时间字符串, value: 该次训练的所有记录列表
  Map<String, List<Map<String, dynamic>>> groupedRecords = {};
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final data = await DatabaseHelper.instance.getAllRecords();
    
    // 🔥 核心逻辑：按时间分组 (精确到分钟)
    // 假设一次训练内所有记录的时间戳非常接近
    Map<String, List<Map<String, dynamic>>> groups = {};
    
    for (var record in data) {
      final dt = DateTime.fromMillisecondsSinceEpoch(record['date']);
      // 格式化为 "2025-02-12 18:30"
      // 这样同一分钟内提交的记录会被归为一次训练
      final key = DateFormat('yyyy-MM-dd HH:mm').format(dt);
      
      if (!groups.containsKey(key)) {
        groups[key] = [];
      }
      groups[key]!.add(record);
    }

    setState(() {
      groupedRecords = groups;
      isLoading = false;
    });
  }

  // 🔥 核心逻辑：删除整次训练
  Future<void> _deleteSession(String key) async {
    final list = groupedRecords[key];
    if (list == null) return;

    // 1. 数据库删除：循环删除该组内的所有 ID
    for (var item in list) {
      await DatabaseHelper.instance.deleteRecord(item['id']);
    }

    // 2. UI 更新：移除该 key
    setState(() {
      groupedRecords.remove(key);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除该次训练记录'), duration: Duration(seconds: 1)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // 将 Map 的 key 转为 List 并排序 (最新的在前)
    final keys = groupedRecords.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('训练历史 (按次)'), backgroundColor: Colors.black),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : keys.isEmpty
              ? const Center(child: Text('暂无历史数据', style: TextStyle(color: Colors.grey)))
              : ListView.separated(
                  itemCount: keys.length,
                  separatorBuilder: (c, i) => const Divider(color: Colors.grey, height: 1),
                  itemBuilder: (context, index) {
                    final key = keys[index];
                    final sessionList = groupedRecords[key]!;
                    
                    // 提取摘要信息
                    // 1. 练了哪些部位 (取第一个动作的肌肉)
                    String muscle = sessionList.first['muscle'];
                    // 2. 总组数
                    int totalSets = sessionList.length;
                    // 3. 动作去重
                    Set<String> exercises = sessionList.map((e) => e['exercise'].toString()).toSet();
                    String exerciseSummary = exercises.take(3).join(', ') + (exercises.length > 3 ? '...' : '');

                    return Dismissible(
                      key: Key(key), // 使用时间 key 作为唯一标识
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      confirmDismiss: (direction) async {
                        return await showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            backgroundColor: Colors.grey[900],
                            title: const Text('删除记录', style: TextStyle(color: Colors.white)),
                            content: Text('确定删除 "$key" 的整次训练记录吗？\n包含 $totalSets 组数据。', style: const TextStyle(color: Colors.grey)),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                              TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除', style: TextStyle(color: Colors.redAccent))),
                            ],
                          )
                        );
                      },
                      onDismissed: (direction) => _deleteSession(key),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        title: Text(
                          key, // 显示日期时间
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 5),
                            Text("部位: $muscle | 总容量: $totalSets 组", style: const TextStyle(color: Colors.blueAccent)),
                            const SizedBox(height: 3),
                            Text("动作: $exerciseSummary", style: const TextStyle(color: Colors.grey, fontSize: 12)),
                          ],
                        ),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
    );
  }
}