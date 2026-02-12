import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'database_helper.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Map<String, dynamic>> records = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final data = await DatabaseHelper.instance.getAllRecords();
    setState(() {
      // 🔥 核心修复：使用 List.of(data) 创建一个可修改的副本
      // 原来的 data 是只读的，直接赋值会导致删除时报错
      records = List.of(data); 
      isLoading = false;
    });
  }

  Future<void> _deleteItem(int id, int index) async {
    await DatabaseHelper.instance.deleteRecord(id);
    setState(() {
      // 现在这里操作的是副本，不会再报错了
      records.removeAt(index); 
    });
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除一条记录'), duration: Duration(seconds: 1)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('历史记录'), backgroundColor: Colors.black),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : records.isEmpty
              ? const Center(child: Text('暂无数据', style: TextStyle(color: Colors.grey)))
              : ListView.separated(
                  itemCount: records.length,
                  separatorBuilder: (c, i) => const Divider(color: Colors.grey, height: 1),
                  itemBuilder: (context, index) {
                    final item = records[index];
                    final date = DateTime.fromMillisecondsSinceEpoch(item['date']);
                    
                    return Dismissible(
                      key: Key(item['id'].toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (direction) => _deleteItem(item['id'], index),
                      child: ListTile(
                        title: Text(
                          "${item['exercise']} ${item['weight']}KG x ${item['reps']}",
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          DateFormat('yyyy-MM-dd HH:mm').format(date) + (item['is_core'] == 1 ? ' ⭐' : ''),
                          style: const TextStyle(color: Colors.grey),
                        ),
                        trailing: Text(
                          "RIR: ${item['rir']}",
                          style: const TextStyle(color: Colors.blueAccent),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}