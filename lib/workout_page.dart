import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'database_helper.dart';
import 'notification_helper.dart';

// 暂存记录模型
class PendingRecord {
  String muscle;
  String exercise;
  String weight;
  String reps;
  int timestamp;

  PendingRecord({
    required this.muscle,
    required this.exercise,
    required this.weight,
    required this.reps,
    required this.timestamp,
  });
}

class WorkoutPage extends StatefulWidget {
  final Set<String> targetMuscles;

  const WorkoutPage({super.key, required this.targetMuscles});

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  final Map<String, List<String>> defaultExercises = {
    '胸': ['平板杠铃卧推', '上斜哑铃卧推', '绳索夹胸', '双杠臂屈伸'],
    '背': ['高位下拉', '坐姿划船', '引体向上', '杠铃划船'],
    '肩': ['哑铃推举', '侧平举', '面拉', '反向飞鸟'],
    '手臂': ['二头弯举', '三头下压', '锤式弯举'],
    '腿': ['深蹲', '腿举', '哈克深蹲', '腿屈伸'],
  };

  List<String> todaysExercises = [];
  List<PendingRecord> tempRecords = []; // 暂存池

  Timer? _uiTimer;
  DateTime? _endTime;
  bool _isResting = false;
  int _totalDuration = 0;

  @override
  void initState() {
    super.initState();
    _loadTodaysExercises();
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    super.dispose();
  }

  void _loadTodaysExercises() {
    for (var muscle in widget.targetMuscles) {
      if (defaultExercises.containsKey(muscle)) {
        todaysExercises.addAll(defaultExercises[muscle]!);
      }
    }
  }

  // 倒计时逻辑
  void _startRestTimer(int duration) {
    HapticFeedback.mediumImpact(); 
    _endTime = DateTime.now().add(Duration(seconds: duration));
    _totalDuration = duration;
    setState(() => _isResting = true);

    NotificationHelper.scheduleNotification(
      seconds: duration, 
      title: '休息结束！⏰', 
      body: '下一组准备开练！'
    );

    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (!mounted) return;
      final remaining = _endTime!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _stopTimer();
        _showTimeUpAlarm();
      } else {
        setState(() {}); 
      }
    });
  }

  void _stopTimer() {
    _uiTimer?.cancel();
    NotificationHelper.cancel();
    setState(() => _isResting = false);
  }

  void _showTimeUpAlarm() {
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('⏰ 休息结束！开始下一组！', style: TextStyle(fontSize: 16)),
        backgroundColor: Colors.redAccent,
        duration: Duration(seconds: 2),
      )
    );
  }

  String get _timerString {
    if (_endTime == null) return "00:00";
    final remaining = _endTime!.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) return "00:00";
    int m = remaining ~/ 60;
    int s = remaining % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  // 🔥 核心功能：完成训练并保存
  Future<void> _finishWorkout() async {
    if (tempRecords.isEmpty) {
      Navigator.pop(context);
      return;
    }

    showDialog(
      context: context, 
      barrierDismissible: false,
      builder: (c) => const Center(child: CircularProgressIndicator())
    );

    // 批量写入
    for (var record in tempRecords) {
      await DatabaseHelper.instance.insertRecord(
        record.muscle,
        record.exercise,
        record.weight,
        record.reps
      );
    }

    if (mounted) {
      Navigator.pop(context); // 关加载圈
      Navigator.pop(context); // 回首页
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('🎉 训练完成！记录已同步'))
      );
    }
  }

  // 监听子组件数据变化
  void _onRecordChange(String exerciseName, String weight, String reps, bool isAdding) {
    if (isAdding) {
      String muscle = widget.targetMuscles.isNotEmpty ? widget.targetMuscles.first : "其他";
      tempRecords.add(PendingRecord(
        muscle: muscle,
        exercise: exerciseName,
        weight: weight,
        reps: reps,
        timestamp: DateTime.now().millisecondsSinceEpoch
      ));
    } else {
      tempRecords.removeWhere((r) => r.exercise == exerciseName && r.weight == weight && r.reps == reps);
    }
    setState(() {}); // 刷新一下，为了更新底部按钮上的数字
  }

  // 🔥 删除动作的逻辑
  void _removeExercise(int index) {
    final removedName = todaysExercises[index];
    setState(() {
      todaysExercises.removeAt(index);
      tempRecords.removeWhere((r) => r.exercise == removedName);
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已删除: $removedName'), duration: const Duration(seconds: 1))
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('正在训练 🔥'), backgroundColor: Colors.black),
      body: Column(
        children: [
          // 计时器区域
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: double.infinity,
            color: _isResting ? Colors.green[900] : Colors.grey[900],
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Text(
                  _isResting ? '休息中: $_timerString' : '准备就绪',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'monospace'),
                ),
                if (_isResting)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 8),
                    child: LinearProgressIndicator(
                      value: 1 - (_endTime!.difference(DateTime.now()).inSeconds / _totalDuration),
                      color: Colors.greenAccent,
                      backgroundColor: Colors.black26,
                    ),
                  ),
              ],
            ),
          ),
          
          // 动作列表区域
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 100),
              itemCount: todaysExercises.length,
              itemBuilder: (context, index) {
                final exerciseName = todaysExercises[index];
                
                return Dismissible(
                  key: Key(exerciseName), 
                  direction: DismissDirection.endToStart, 
                  background: Container(
                    color: Colors.redAccent,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete, color: Colors.white, size: 30),
                  ),
                  onDismissed: (direction) => _removeExercise(index),
                  child: ExerciseCard(
                    name: exerciseName,
                    onSetCompleted: _startRestTimer,
                    onDataChanged: _onRecordChange,
                  ),
                );
              },
            ),
          ),
        ],
      ),
      
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SizedBox(
          width: double.infinity,
          height: 55,
          child: ElevatedButton(
            onPressed: tempRecords.isEmpty ? null : _finishWorkout, 
            style: ElevatedButton.styleFrom(
              backgroundColor: tempRecords.isEmpty ? Colors.grey[800] : Colors.blueAccent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
            ),
            child: Text(
              tempRecords.isEmpty 
                  ? '请先开始训练 (打钩)' 
                  : '完成训练 (${tempRecords.length}组记录)', 
              style: TextStyle(
                fontSize: 18, 
                fontWeight: FontWeight.bold, 
                color: tempRecords.isEmpty ? Colors.grey : Colors.white
              )
            ),
          ),
        ),
      ),
    );
  }
}

class ExerciseCard extends StatefulWidget {
  final String name;
  final Function(int) onSetCompleted;
  final Function(String, String, String, bool) onDataChanged; 

  const ExerciseCard({
    super.key, 
    required this.name, 
    required this.onSetCompleted,
    required this.onDataChanged
  });

  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class SetData {
  String weight; String reps; bool isDone;
  SetData({required this.weight, required this.reps, this.isDone = false});
}

class _ExerciseCardState extends State<ExerciseCard> {
  int restSeconds = 90; 
  List<SetData> sets = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _initSetData();
  }

  Future<void> _initSetData() async {
    final lastLog = await DatabaseHelper.instance.getLastLog(widget.name);
    if (mounted) {
      setState(() {
        if (lastLog != null) {
          sets.add(SetData(weight: lastLog['weight']!, reps: lastLog['reps']!));
        } else {
          sets.add(SetData(weight: '40', reps: '12'));
        }
        isLoading = false;
      });
    }
  }

  void _addSet() {
    setState(() {
      sets.add(SetData(weight: sets.last.weight, reps: sets.last.reps));
    });
  }

  void _showRestTimeDialog() {
    TextEditingController _controller = TextEditingController(text: restSeconds.toString());
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: Colors.grey[900],
              title: const Text('设置休息时长', style: TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 30, color: Colors.blueAccent, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(suffixText: '秒', border: InputBorder.none),
                    onChanged: (val) {
                      int? v = int.tryParse(val);
                      if (v != null) restSeconds = v;
                    },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _timeBtn('-30s', () {
                        if (restSeconds >= 30) {
                          restSeconds -= 30;
                          _controller.text = restSeconds.toString();
                          setStateDialog(() {});
                        }
                      }),
                      _timeBtn('+30s', () {
                        restSeconds += 30;
                        _controller.text = restSeconds.toString();
                        setStateDialog(() {});
                      }),
                    ],
                  )
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    int? finalVal = int.tryParse(_controller.text);
                    if (finalVal != null && finalVal > 0) {
                      setState(() => restSeconds = finalVal);
                    }
                    Navigator.pop(context);
                  },
                  child: const Text('确定', style: TextStyle(fontSize: 18)),
                )
              ],
            );
          },
        );
      }
    );
  }

  Widget _timeBtn(String label, VoidCallback onTap) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[800]),
      child: Text(label, style: const TextStyle(color: Colors.white)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()));

    return Card(
      color: Colors.grey[900],
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(widget.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                TextButton.icon(
                  onPressed: _showRestTimeDialog,
                  icon: const Icon(Icons.timer, size: 16, color: Colors.blueAccent),
                  label: Text('${restSeconds}s', style: const TextStyle(color: Colors.blueAccent, fontSize: 16)),
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.blueAccent.withOpacity(0.1),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
                  ),
                )
              ],
            ),
            ...sets.asMap().entries.map((entry) {
              SetData set = entry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Text('组 ${entry.key + 1}', style: const TextStyle(color: Colors.grey)),
                    const SizedBox(width: 15),
                    Expanded(child: _buildInput(set.weight, (v) => set.weight = v, 'KG')),
                    const SizedBox(width: 10),
                    Expanded(child: _buildInput(set.reps, (v) => set.reps = v, '次')),
                    const SizedBox(width: 15),
                    GestureDetector(
                      onTap: () {
                        setState(() => set.isDone = !set.isDone);
                        if (set.isDone) {
                          widget.onSetCompleted(restSeconds);
                          widget.onDataChanged(widget.name, set.weight, set.reps, true);
                        } else {
                          widget.onDataChanged(widget.name, set.weight, set.reps, false);
                        }
                      },
                      child: Icon(
                        set.isDone ? Icons.check_circle : Icons.check_circle_outline,
                        color: set.isDone ? Colors.greenAccent : Colors.grey,
                        size: 30,
                      ),
                    )
                  ],
                ),
              );
            }).toList(),
            TextButton(onPressed: _addSet, child: const Text("+ 添加一组")),
          ],
        ),
      ),
    );
  }

  Widget _buildInput(String initial, Function(String) onChanged, String label) {
    return TextField(
      controller: TextEditingController(text: initial)..selection = TextSelection.collapsed(offset: initial.length),
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white),
      onChanged: onChanged,
      decoration: InputDecoration(
        suffixText: label,
        isDense: true,
        filled: true,
        fillColor: Colors.black,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}