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
  List<Map<String, dynamic>> currentData = []; 
  bool isLoading = true;
  
  // 0: 极限力量 1RM, 1: 核心容量 Volume
  int metricType = 0; 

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
    
    List<Map<String, dynamic>> rawData;
    
    // 根据模式加载不同数据 (这里配合了 DatabaseHelper 的最新修复)
    if (metricType == 0) {
      final data = await DatabaseHelper.instance.getExerciseTrendData(name);
      rawData = data.map((e) => {'date': e['date'], 'value': e['oneRM']}).toList();
    } else {
      final data = await DatabaseHelper.instance.getExerciseVolumeData(name);
      rawData = data.map((e) => {'date': e['date'], 'value': e['volume']}).toList();
    }

    setState(() {
      currentData = rawData;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('进阶分析'),
        backgroundColor: Colors.black,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.blueAccent,
          labelColor: Colors.blueAccent,
          unselectedLabelColor: Colors.grey,
          tabs: const [
            Tab(text: '📅 本月趋势'),
            Tab(text: '📈 历史全貌'),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[900],
            child: Column(
              children: [
                coreExercises.isEmpty 
                  ? const Text('暂无核心动作 (请在训练时标记 ⭐)', style: TextStyle(color: Colors.grey))
                  : DropdownButton<String>(
                      value: selectedExercise,
                      isExpanded: true,
                      dropdownColor: Colors.grey[800],
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                      underline: Container(height: 1, color: Colors.blueAccent),
                      items: coreExercises.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => selectedExercise = val);
                          _loadTrend(val);
                        }
                      },
                    ),
                const SizedBox(height: 16),
                
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: selectedExercise == null ? null : () { 
                          setState(() => metricType = 0); 
                          _loadTrend(selectedExercise!); 
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: metricType == 0 ? Colors.blueAccent : Colors.black,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.blueAccent),
                          ),
                          child: const Center(child: Text("💥 极限力量 (1RM)", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: selectedExercise == null ? null : () { 
                          setState(() => metricType = 1); 
                          _loadTrend(selectedExercise!); 
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: metricType == 1 ? Colors.green : Colors.black,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green),
                          ),
                          child: const Center(child: Text("🔋 核心容量 (前4组)", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          Expanded(
            child: isLoading 
              ? const Center(child: CircularProgressIndicator())
              : Padding(
                  padding: const EdgeInsets.fromLTRB(8, 20, 24, 10), // 给右边留点空隙
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildMonthChart(),
                      _buildHistoryChart(),
                    ],
                  ),
                ),
          ),
        ],
      ),
    );
  }

  // --- 构建月度柱状图 ---
  Widget _buildMonthChart() {
    final now = DateTime.now();
    final monthData = currentData.where((item) {
      final dt = DateTime.fromMillisecondsSinceEpoch(item['date']);
      return dt.year == now.year && dt.month == now.month;
    }).toList();

    if (monthData.isEmpty) return const Center(child: Text('本月暂无数据', style: TextStyle(color: Colors.grey)));

    double maxY = _getMaxValue(monthData);

    return BarChart(
      BarChartData(
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => Colors.grey[900]!,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              return BarTooltipItem(
                rod.toY.toStringAsFixed(0),
                const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              );
            },
          ),
        ),
        // 🔥 开启网格线
        gridData: FlGridData(
          show: true, 
          drawVerticalLine: false, 
          horizontalInterval: maxY / 5 == 0 ? 10 : maxY / 5, // 自动计算间隔
          getDrawingHorizontalLine: (value) => FlLine(color: Colors.grey[800]!, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          // 🔥 开启左侧坐标轴 (Y轴)
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40, 
              getTitlesWidget: (value, meta) {
                if (value == 0) return const SizedBox();
                return Text(value.toInt().toString(), style: const TextStyle(color: Colors.grey, fontSize: 10));
              },
            ),
          ),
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
                toY: entry.value['value'],
                color: metricType == 0 ? Colors.blueAccent : Colors.greenAccent,
                width: 16,
                borderRadius: BorderRadius.circular(4),
                // 背景槽
                backDrawRodData: BackgroundBarChartRodData(show: true, toY: maxY * 1.1, color: Colors.grey[900]),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  // --- 构建历史曲线图 ---
  Widget _buildHistoryChart() {
    if (currentData.isEmpty) return const Center(child: Text('暂无历史数据', style: TextStyle(color: Colors.grey)));

    List<FlSpot> spots = [];
    for (int i = 0; i < currentData.length; i++) {
      spots.add(FlSpot(i.toDouble(), currentData[i]['value']));
    }

    double maxY = _getMaxValue(currentData);

    return LineChart(
      LineChartData(
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => Colors.grey[800]!,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                return LineTooltipItem(
                  spot.y.toStringAsFixed(0),
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                );
              }).toList();
            },
          ),
        ),
        // 🔥 开启网格线
        gridData: FlGridData(
          show: true, 
          drawVerticalLine: false, 
          horizontalInterval: maxY / 5 == 0 ? 10 : maxY / 5,
          getDrawingHorizontalLine: (value) => FlLine(color: Colors.grey[800]!, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          // 🔥 开启左侧坐标轴 (Y轴)
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true, 
              reservedSize: 40, 
              getTitlesWidget: (val, meta) => Text(val.toInt().toString(), style: const TextStyle(color: Colors.grey, fontSize: 10))
            )
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (val, meta) {
                int index = val.toInt();
                if (index >= 0 && index < currentData.length) {
                   // 防止标签太密，如果点太多，只显示部分
                   if (currentData.length > 7 && index % 2 != 0) return const SizedBox();
                   
                   final dt = DateTime.fromMillisecondsSinceEpoch(currentData[index]['date']);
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
            color: metricType == 0 ? Colors.blueAccent : Colors.greenAccent,
            barWidth: 4,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(show: true, color: (metricType == 0 ? Colors.blueAccent : Colors.greenAccent).withOpacity(0.2)),
          ),
        ],
      ),
    );
  }
  
  double _getMaxValue(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return 100;
    double max = data.map((e) => e['value'] as double).reduce((a, b) => a > b ? a : b);
    return max == 0 ? 100 : max; // 防止除以0
  }
}