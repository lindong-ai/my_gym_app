import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'database_helper.dart';
import 'notification_helper.dart';

// --- 数据模型 ---
class PendingRecord {
  String muscle; String exercise; String weight; String reps; int rir; bool isCore; int timestamp;
  PendingRecord({required this.muscle, required this.exercise, required this.weight, required this.reps, required this.rir, required this.isCore, required this.timestamp});
  Map<String, dynamic> toJson() => {'muscle': muscle, 'exercise': exercise, 'weight': weight, 'reps': reps, 'rir': rir, 'isCore': isCore, 'timestamp': timestamp};
  factory PendingRecord.fromJson(Map<String, dynamic> json) => PendingRecord(muscle: json['muscle'], exercise: json['exercise'], weight: json['weight'], reps: json['reps'], rir: json['rir'], isCore: json['isCore'], timestamp: json['timestamp']);
}

class WorkoutPage extends StatefulWidget {
  final Set<String> targetMuscles;
  final List<PendingRecord>? restoreData;
  const WorkoutPage({super.key, required this.targetMuscles, this.restoreData});

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  // 预设动作库
  final Map<String, List<String>> defaultExercises = {
    '胸': ['平板杠铃卧推', '上斜哑铃卧推', '绳索夹胸', '双杠臂屈伸', '器械推胸', '俯卧撑'],
    '背': ['高位下拉', '坐姿划船', '引体向上', '杠铃划船', '直臂下压', '山羊挺身'],
    '肩': ['哑铃推举', '侧平举', '面拉', '反向飞鸟', '史密斯推举', '前平举'],
    '手臂': ['二头弯举', '三头下压', '锤式弯举', '窄距卧推', '牧师凳弯举'],
    '腿': ['深蹲', '腿举', '哈克深蹲', '腿屈伸', '直腿硬拉', '俯卧腿弯举'],
  };

  // 🔥 新增：自定义动作的临时字典 (动作名 -> 部位)
  Map<String, String> customExerciseMap = {};

  List<String> todaysExercises = [];
  List<PendingRecord> tempRecords = [];
  Timer? _uiTimer;
  DateTime? _endTime;
  bool _isResting = false;
  int _totalDuration = 0;

  @override
  void initState() { super.initState(); _initWorkout(); }
  @override
  void dispose() { _uiTimer?.cancel(); super.dispose(); }

  Future<void> _initWorkout() async {
    // 1. 恢复模式
    if (widget.restoreData != null && widget.restoreData!.isNotEmpty) {
      setState(() {
        tempRecords = widget.restoreData!;
        for (var r in tempRecords) {
          if (!todaysExercises.contains(r.exercise)) todaysExercises.add(r.exercise);
          // 恢复时顺便记住部位，防止下次找不到
          customExerciseMap[r.exercise] = r.muscle;
        }
      });
      return; 
    }

    // 2. 智能组合模式
    List<String> comboHistory = await DatabaseHelper.instance.getExercisesByCombination(widget.targetMuscles);
    if (comboHistory.isNotEmpty) {
      if (mounted) {
        setState(() => todaysExercises = comboHistory);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已加载智能训练模板 🧠'), duration: Duration(seconds: 2)));
      }
      return;
    }

    // 3. 拼凑模式
    List<String> mixedList = [];
    for (var muscle in widget.targetMuscles) {
      List<String> history = await DatabaseHelper.instance.getLastWorkoutExercises(muscle);
      if (history.isNotEmpty) {
        for (var h in history) { if (!mixedList.contains(h)) mixedList.add(h); }
      } else {
        if (defaultExercises.containsKey(muscle)) {
          for (var d in defaultExercises[muscle]!.take(3)) { if (!mixedList.contains(d)) mixedList.add(d); }
        }
      }
    }
    if (mounted) setState(() => todaysExercises = mixedList);
  }

  // 🔥 核心修改：查找部位逻辑升级
  String _findMuscleForExercise(String exerciseName) {
    // 1. 先查自定义字典 (用户刚才手动指定的)
    if (customExerciseMap.containsKey(exerciseName)) {
      return customExerciseMap[exerciseName]!;
    }

    // 2. 再查默认库
    for (var entry in defaultExercises.entries) {
      if (entry.value.contains(exerciseName)) {
        return entry.key; 
      }
    }
    
    // 3. 实在找不到，默认为选中的第一个部位 (兜底)
    return widget.targetMuscles.isNotEmpty ? widget.targetMuscles.first : "其他";
  }

  // 🔥 核心修改：添加动作弹窗
  void _showAddExerciseDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.grey[900],
      isScrollControlled: true, // 允许全屏防止键盘遮挡
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            height: 500,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("添加动作", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView(
                    children: widget.targetMuscles.map((muscle) {
                      final list = defaultExercises[muscle] ?? [];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(muscle, style: const TextStyle(color: Colors.blueAccent, fontSize: 16)),
                          Wrap(spacing: 8, children: list.map((ex) {
                            final isAdded = todaysExercises.contains(ex);
                            return ActionChip(
                              label: Text(ex),
                              backgroundColor: isAdded ? Colors.green[800] : Colors.grey[800],
                              labelStyle: const TextStyle(color: Colors.white),
                              onPressed: () { if (!isAdded) { setState(() => todaysExercises.add(ex)); Navigator.pop(context); } },
                            );
                          }).toList()),
                          const SizedBox(height: 10),
                        ],
                      );
                    }).toList(),
                  ),
                ),
                // 输入框
                TextField(
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: '输入自定义动作...',
                    hintStyle: TextStyle(color: Colors.grey),
                    enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.grey)),
                  ),
                  onSubmitted: (val) async {
                    if (val.isNotEmpty) {
                      // 🔥 检查是否是陌生动作
                      String muscle = _findMuscleForExercise(val);
                      bool isUnknown = !defaultExercises.values.any((list) => list.contains(val)) && !customExerciseMap.containsKey(val);

                      if (isUnknown) {
                        // 如果不认识，询问用户
                        String? selectedMuscle = await _showMuscleSelectionDialog(val);
                        if (selectedMuscle != null) {
                          // 记下来！
                          setState(() {
                            customExerciseMap[val] = selectedMuscle;
                            todaysExercises.add(val);
                          });
                          Navigator.pop(context);
                        }
                      } else {
                        // 认识，直接加
                        setState(() => todaysExercises.add(val));
                        Navigator.pop(context);
                      }
                    }
                  },
                )
              ],
            ),
          ),
        );
      },
    );
  }

  // 🔥 新增：询问部位的弹窗
  Future<String?> _showMuscleSelectionDialog(String exerciseName) async {
    return await showDialog<String>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          backgroundColor: Colors.grey[900],
          title: Text('"$exerciseName" 是练哪里的？', style: const TextStyle(color: Colors.white, fontSize: 18)),
          children: [
            ...defaultExercises.keys.map((m) => SimpleDialogOption(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
              child: Text(m, style: const TextStyle(color: Colors.blueAccent, fontSize: 16)),
              onPressed: () => Navigator.pop(context, m),
            )),
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
              child: const Text("其他", style: TextStyle(color: Colors.grey, fontSize: 16)),
              onPressed: () => Navigator.pop(context, "其他"),
            ),
          ],
        );
      }
    );
  }

  void _removeExercise(int index) {
    final name = todaysExercises[index];
    setState(() { todaysExercises.removeAt(index); tempRecords.removeWhere((r) => r.exercise == name); });
    _saveDraft();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已移除: $name'), duration: const Duration(seconds: 1)));
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    if (tempRecords.isEmpty) { prefs.remove('workout_draft'); return; }
    await prefs.setString('workout_draft', jsonEncode(tempRecords.map((e) => e.toJson()).toList()));
    await prefs.setString('draft_muscles', jsonEncode(widget.targetMuscles.toList()));
  }

  Future<void> _clearDraft() async { final prefs = await SharedPreferences.getInstance(); await prefs.remove('workout_draft'); await prefs.remove('draft_muscles'); }

  void _startRestTimer(int duration) {
    HapticFeedback.mediumImpact();
    _endTime = DateTime.now().add(Duration(seconds: duration));
    _totalDuration = duration;
    setState(() => _isResting = true);
    NotificationHelper.scheduleNotification(seconds: duration, title: '休息结束！⏰', body: '下一组准备开练！');
    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (!mounted) return;
      final remaining = _endTime!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) { _stopTimer(); HapticFeedback.heavyImpact(); } else { setState(() {}); }
    });
  }

  void _stopTimer() { _uiTimer?.cancel(); NotificationHelper.cancel(); setState(() => _isResting = false); }

  // 🔥 提交时使用 batchTimestamp 修复毫秒误差
  Future<void> _finishWorkout() async {
    if (tempRecords.isEmpty) return;
    showDialog(context: context, barrierDismissible: false, builder: (c) => const Center(child: CircularProgressIndicator()));
    
    // 统一时间戳
    final int batchTimestamp = DateTime.now().millisecondsSinceEpoch;

    for (var record in tempRecords) {
      await DatabaseHelper.instance.insertRecord(
        record.muscle, record.exercise, record.weight, record.reps, record.rir, record.isCore, 
        batchTimestamp 
      );
    }
    await _clearDraft();
    if (mounted) { Navigator.pop(context); Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('🎉 训练完成！'))); }
  }

  void _discardWorkout() {
    showDialog(context: context, builder: (context) => AlertDialog(backgroundColor: Colors.grey[900], title: const Text('放弃本次训练？', style: TextStyle(color: Colors.white)), content: const Text('所有记录将丢失。', style: TextStyle(color: Colors.grey)), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')), TextButton(onPressed: () { _clearDraft(); Navigator.pop(context); Navigator.pop(context); }, child: const Text('放弃', style: TextStyle(color: Colors.redAccent)))]));
  }

  void _onRecordChange(String exerciseName, String weight, String reps, int rir, bool isCore, bool isAdding) {
    if (isAdding) {
      // 🔥 使用升级后的查找逻辑
      String realMuscle = _findMuscleForExercise(exerciseName);
      tempRecords.add(PendingRecord(muscle: realMuscle, exercise: exerciseName, weight: weight, reps: reps, rir: rir, isCore: isCore, timestamp: DateTime.now().millisecondsSinceEpoch));
    } else {
      final index = tempRecords.indexWhere((r) => r.exercise == exerciseName && r.weight == weight && r.reps == reps);
      if (index != -1) tempRecords.removeAt(index);
    }
    setState(() {}); _saveDraft();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async { if (tempRecords.isEmpty) return true; _discardWorkout(); return false; },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('正在训练 🔥'), backgroundColor: Colors.black),
        body: Column(children: [
          AnimatedContainer(duration: const Duration(milliseconds: 300), width: double.infinity, color: _isResting ? Colors.green[900] : Colors.grey[900], padding: const EdgeInsets.symmetric(vertical: 12), child: Column(children: [Text(_isResting ? '休息中: ${_timerString}' : '准备就绪', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'monospace'))])),
          Expanded(child: ListView.builder(padding: const EdgeInsets.only(bottom: 120), itemCount: todaysExercises.length + 1, itemBuilder: (context, index) {
            if (index == todaysExercises.length) {
              return Padding(padding: const EdgeInsets.all(20.0), child: TextButton.icon(onPressed: _showAddExerciseDialog, icon: const Icon(Icons.add_circle_outline, color: Colors.blueAccent, size: 28), label: const Text("添加动作", style: TextStyle(color: Colors.blueAccent, fontSize: 18)), style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15), side: const BorderSide(color: Colors.blueAccent, width: 1), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))));
            }
            final exerciseName = todaysExercises[index];
            return Dismissible(key: Key(exerciseName), direction: DismissDirection.endToStart, background: Container(color: Colors.red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete, color: Colors.white, size: 30)), onDismissed: (direction) => _removeExercise(index), child: ExerciseCard(key: PageStorageKey(exerciseName), name: exerciseName, onSetCompleted: _startRestTimer, onDataChanged: _onRecordChange));
          })),
        ]),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: Container(color: Colors.black.withOpacity(0.9), padding: const EdgeInsets.all(16), child: Row(children: [
          Expanded(child: SizedBox(height: 55, child: ElevatedButton(onPressed: _discardWorkout, style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[800], shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))), child: const Text('放弃', style: TextStyle(fontSize: 18, color: Colors.white))))),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: SizedBox(height: 55, child: ElevatedButton(onPressed: tempRecords.isEmpty ? null : _finishWorkout, style: ElevatedButton.styleFrom(backgroundColor: tempRecords.isEmpty ? Colors.grey[800] : Colors.blueAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))), child: Text(tempRecords.isEmpty ? '请打钩' : '完成 (${tempRecords.length})', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tempRecords.isEmpty ? Colors.grey : Colors.white))))),
        ])),
      ),
    );
  }

  String get _timerString {
    if (_endTime == null) return "00:00";
    final remaining = _endTime!.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) return "00:00";
    return '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}';
  }
}

// --- ExerciseCard 及其 SetData 保持不变 (已包含休息时长修改逻辑) ---
class ExerciseCard extends StatefulWidget {
  final String name;
  final Function(int) onSetCompleted;
  final Function(String, String, String, int, bool, bool) onDataChanged;
  const ExerciseCard({super.key, required this.name, required this.onSetCompleted, required this.onDataChanged});
  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class SetData {
  TextEditingController weightCtrl; TextEditingController repsCtrl; bool isDone; int rir;
  SetData({required String weight, required String reps, this.isDone = false, this.rir = 0}) : weightCtrl = TextEditingController(text: weight), repsCtrl = TextEditingController(text: reps);
}

class _ExerciseCardState extends State<ExerciseCard> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  int restSeconds = 90; List<SetData> sets = []; bool isLoading = true; bool isCoreAction = false;

  @override
  void initState() { super.initState(); _initSetData(); }
  @override
  void dispose() { for (var s in sets) { s.weightCtrl.dispose(); s.repsCtrl.dispose(); } super.dispose(); }

  Future<void> _initSetData() async {
    final lastLog = await DatabaseHelper.instance.getLastLog(widget.name);
    if (mounted) { setState(() { if (lastLog != null) { sets.add(SetData(weight: lastLog['weight']!, reps: lastLog['reps']!)); } else { sets.add(SetData(weight: '40', reps: '12')); } isLoading = false; }); }
  }

  void _showRestTimeDialog() {
    TextEditingController controller = TextEditingController(text: restSeconds.toString());
    showDialog(context: context, builder: (context) {
      return AlertDialog(
        backgroundColor: Colors.grey[900], title: const Text('休息时长 (秒)', style: TextStyle(color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: controller, keyboardType: TextInputType.number, textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, color: Colors.blueAccent, fontWeight: FontWeight.bold), decoration: const InputDecoration(border: InputBorder.none, suffixText: '秒', suffixStyle: TextStyle(color: Colors.grey, fontSize: 16))),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            ElevatedButton(onPressed: () { int v = (int.tryParse(controller.text) ?? 90) - 30; if (v < 10) v = 10; controller.text = v.toString(); }, style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[800]), child: const Text('-30s', style: TextStyle(color: Colors.white))),
            ElevatedButton(onPressed: () { int v = (int.tryParse(controller.text) ?? 90) + 30; controller.text = v.toString(); }, style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[800]), child: const Text('+30s', style: TextStyle(color: Colors.white))),
          ])
        ]),
        actions: [TextButton(onPressed: () { setState(() { restSeconds = int.tryParse(controller.text) ?? 90; }); Navigator.pop(context); }, child: const Text('确定', style: TextStyle(fontSize: 18)))],
      );
    });
  }

  Future<int?> _showRIRDialog() async {
    return await showDialog<int>(context: context, builder: (context) => AlertDialog(backgroundColor: Colors.grey[900], title: const Text('余量 (RIR)', style: TextStyle(color: Colors.white)), content: Wrap(spacing: 10, children: [0, 1, 2, 3, 4].map((rir) => ChoiceChip(label: Text(rir == 4 ? '4+' : '$rir', style: const TextStyle(color: Colors.white)), selected: false, backgroundColor: Colors.grey[800], onSelected: (_) => Navigator.pop(context, rir))).toList())));
  }

  void _removeSet(int index) {
    if (sets.length <= 1) return;
    final removedSet = sets[index];
    setState(() { sets.removeAt(index); });
    if (removedSet.isDone) { widget.onDataChanged(widget.name, removedSet.weightCtrl.text, removedSet.repsCtrl.text, removedSet.rir, isCoreAction, false); }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (isLoading) return const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()));
    return Card(color: Colors.grey[900], margin: const EdgeInsets.all(12), child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [Text(widget.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)), const SizedBox(width: 8), GestureDetector(onTap: () => setState(() => isCoreAction = !isCoreAction), child: Icon(isCoreAction ? Icons.star : Icons.star_border, color: isCoreAction ? Colors.amber : Colors.grey[600]))]),
        TextButton.icon(onPressed: _showRestTimeDialog, icon: const Icon(Icons.timer, size: 16, color: Colors.blueAccent), label: Text('${restSeconds}s', style: const TextStyle(color: Colors.blueAccent)), style: TextButton.styleFrom(backgroundColor: Colors.blueAccent.withOpacity(0.1), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)))
      ]),
      ...sets.asMap().entries.map((entry) {
        SetData set = entry.value;
        return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
          GestureDetector(onTap: () => _removeSet(entry.key), child: const Padding(padding: EdgeInsets.only(right: 12), child: Icon(Icons.close, color: Colors.redAccent, size: 20))),
          Expanded(child: TextField(controller: set.weightCtrl, keyboardType: TextInputType.number, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white), decoration: InputDecoration(suffixText: 'KG', isDense: true, filled: true, fillColor: Colors.black, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))))), const SizedBox(width: 10),
          Expanded(child: TextField(controller: set.repsCtrl, keyboardType: TextInputType.number, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white), decoration: InputDecoration(suffixText: '次', isDense: true, filled: true, fillColor: Colors.black, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))))), const SizedBox(width: 15),
          GestureDetector(onTap: () async { if (!set.isDone) { final rir = await _showRIRDialog(); if (rir == null) return; setState(() { set.rir = rir; set.isDone = true; }); widget.onSetCompleted(restSeconds); widget.onDataChanged(widget.name, set.weightCtrl.text, set.repsCtrl.text, set.rir, isCoreAction, true); } else { setState(() => set.isDone = false); widget.onDataChanged(widget.name, set.weightCtrl.text, set.repsCtrl.text, set.rir, isCoreAction, false); } }, child: Icon(set.isDone ? Icons.check_circle : Icons.check_circle_outline, color: set.isDone ? Colors.greenAccent : Colors.grey, size: 30))
        ]));
      }).toList(),
      TextButton(onPressed: () => setState(() => sets.add(SetData(weight: sets.last.weightCtrl.text, reps: sets.last.repsCtrl.text))), child: const Text("+ 添加一组")),
    ])));
  }
}