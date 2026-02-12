import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'database_helper.dart';
import 'package:intl/intl.dart';

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String? selectedExercise;
  List<String> coreExercises = [];
  
  // 数据源
  List<Map<String, dynamic>> allData = []; // 所有数据
  List<Map<String, dynamic>> monthData = []; // 本月数据

  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    final exercises = await DatabaseHelper.instance.getCoreExercises();
    setState(() {
      coreExercises = exercises;
      if (exercises.isNotEmpty) {
        selectedExercise = exercises.first;
        _loadTrend(selectedExercise!);
      } else {
        isLoading = false;
      }
    });
  }

  Future<void> _loadTrend(String name) async {
    setState(() => isLoading = true);
    final data = await DatabaseHelper.instance.getExerciseTrendData(name);
    
    final now = DateTime.now();
    // 筛选本月数据
    final currentMonthData = data.where((item) {
      final dt = DateTime.fromMillisecondsSinceEpoch(item['date']);
      return dt.year == now.year && dt.month == now.month;
    }).toList();

    setState(() {
      allData = data;
      monthData = currentMonthData;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('力量分析'),
        backgroundColor: Colors.black,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.blueAccent,
          labelColor: Colors.blueAccent,
          unselectedLabelColor: Colors.grey,
          tabs: const [
            Tab(text: '📅 本月趋势 (柱状)'),
            Tab(text: '📈 历史全貌 (曲线)'),
          ],
        ),
      ),
      body: Column(
        children: [
          // 顶部动作选择器
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: coreExercises.isEmpty 
              ? const Text('暂无核心动作，请在训练时点击 ⭐ 标记', style: TextStyle(color: Colors.grey))
              : DropdownButton<String>(
                  value: selectedExercise,
                  isExpanded: true,
                  dropdownColor: Colors.grey[900],
                  style: const TextStyle(color: Colors.white, fontSize: 18),
                  items: coreExercises.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => selectedExercise = val);
                      _loadTrend(val);
                    }
                  },
                ),
          ),
          
          // 图表区域
          Expanded(
            child: isLoading 
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildMonthChart(),
                    _buildHistoryChart(),
                  ],
                ),
          ),
        ],
      ),
    );
  }

  // --- 1. 月度柱状图 ---
  Widget _buildMonthChart() {
    if (monthData.isEmpty) return const Center(child: Text('本月暂无训练记录', style: TextStyle(color: Colors.grey)));

    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: BarChart(
        BarChartData(
          gridData: const FlGridData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (val, meta) {
                  int index = val.toInt();
                  if (index >= 0 && index < monthData.length) {
                    final dt = DateTime.fromMillisecondsSinceEpoch(monthData[index]['date']);
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text("${dt.day}日", style: const TextStyle(color: Colors.grey, fontSize: 10)),
                    );
                  }
                  return const SizedBox();
                },
              ),
            ),
          ),
          borderData: FlBorderData(show: false),
          barGroups: monthData.asMap().entries.map((entry) {
            return BarChartGroupData(
              x: entry.key,
              barRods: [
                BarChartRodData(
                  toY: entry.value['oneRM'],
                  color: Colors.blueAccent,
                  width: 16,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  // --- 2. 历史曲线图 ---
  Widget _buildHistoryChart() {
    if (allData.isEmpty) return const Center(child: Text('暂无历史数据', style: TextStyle(color: Colors.grey)));

    List<FlSpot> spots = [];
    for (int i = 0; i < allData.length; i++) {
      spots.add(FlSpot(i.toDouble(), allData[i]['oneRM']));
    }

    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: LineChart(
        LineChartData(
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (val, meta) {
                  int index = val.toInt();
                  if (index >= 0 && index < allData.length) {
                    final dt = DateTime.fromMillisecondsSinceEpoch(allData[index]['date']);
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(DateFormat('MM-dd').format(dt), style: const TextStyle(color: Colors.grey, fontSize: 10)),
                    );
                  }
                  return const SizedBox();
                },
              ),
            ),
          ),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              color: Colors.greenAccent,
              barWidth: 3,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(show: true, color: Colors.greenAccent.withOpacity(0.1)),
            ),
          ],
        ),
      ),
    );
  }
}