import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/foods.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'dashboard_screen.dart' show kMealColors;

/// สรุปรายเดือน จาก /api/dashboard/summary และ /api/weight/history
class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key});

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _summary;
  List<WeightPoint> _weights = [];
  int _weightSpan = 1; // กราฟน้ำหนัก: 1, 3 หรือ 6 เดือน
  bool _loading = false;
  String? _error;

  static const _monthNames = [
    'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
    'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม',
  ];

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_onAppChanged);
    _load();
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_onAppChanged);
    super.dispose();
  }

  int _mealCount = AppState.instance.todayMeals.length;

  // บันทึกมื้อหรือน้ำหนักใหม่ → โหลดสรุปใหม่
  void _onAppChanged() {
    final count = AppState.instance.todayMeals.length;
    if (count != _mealCount) {
      _mealCount = count;
      _load();
    }
  }

  String get _monthKey => '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = AppState.instance.api;
      final summary = await api.dashboardSummary(_monthKey);
      final weights = await _fetchWeights();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _weights = weights;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime get _rangeStart => DateTime(_month.year, _month.month - _weightSpan + 1);

  Future<List<WeightPoint>> _fetchWeights() async {
    final rows = await AppState.instance.api.weightHistory(month: _monthKey, span: _weightSpan);
    final end = DateTime(_month.year, _month.month + 1);
    return [
      for (final w in rows)
        if (DateTime.tryParse('${w['logged_at']}') != null)
          WeightPoint(DateTime.parse('${w['logged_at']}').toLocal(), toDouble(w['weight']) ?? 0),
    ].where((w) => !w.at.isBefore(_rangeStart) && w.at.isBefore(end)).toList();
  }

  Future<void> _setWeightSpan(int span) async {
    setState(() => _weightSpan = span);
    try {
      final weights = await _fetchWeights();
      if (mounted) setState(() => _weights = weights);
    } catch (e) {
      if (mounted) showSnack(context, 'โหลดน้ำหนักไม่ได้: $e');
    }
  }

  void _shift(int months) {
    setState(() => _month = DateTime(_month.year, _month.month + months));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    return RefreshIndicator(
      color: kGreenDark,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text('สรุปรายเดือน', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kInk)),
          const SizedBox(height: 6),
          // แถบเลือกเดือน: พื้นเขียวอ่อน ปุ่มลูกศรวงกลมเขียว ให้เห็นชัดว่าย้อนดูเดือนก่อนได้
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: kGreenBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kGreen.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                IconButton.filled(
                  tooltip: 'เดือนก่อน',
                  style: IconButton.styleFrom(backgroundColor: kGreenDark, foregroundColor: Colors.white),
                  onPressed: _loading ? null : () => _shift(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text('${_monthNames[_month.month - 1]} ${_month.year + 543}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kGreenText)),
                ),
                IconButton.filled(
                  tooltip: 'เดือนถัดไป',
                  style: IconButton.styleFrom(
                    backgroundColor: kGreenDark,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: kBorder,
                    disabledForegroundColor: Colors.white,
                  ),
                  onPressed: (_loading || _isCurrentMonth) ? null : () => _shift(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_loading && s == null)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(color: kGreenDark)),
            )
          else if (_error != null)
            AlertCard(level: AlertLevel.danger, title: 'โหลดสรุปไม่ได้', detail: _error!)
          else if (s != null)
            ..._content(s),
        ],
      ),
    );
  }

  List<Widget> _content(Map<String, dynamic> s) {
    final goal = toDouble(s['goal']) ?? AppState.instance.dailyGoal ?? 2000;
    final daysLogged = (s['days_logged'] as num?)?.toInt() ?? 0;
    if (daysLogged == 0) {
      return const [
        AppCard(
          child: Column(
            children: [
              Icon(Icons.event_note_outlined, size: 40, color: kMuted),
              SizedBox(height: 8),
              Text('เดือนนี้ยังไม่มีมื้อที่บันทึก', style: TextStyle(fontSize: 15, color: kMuted)),
            ],
          ),
        ),
      ];
    }
    final daily = ((s['daily'] as List?) ?? []).map((e) => toDouble((e as Map)['calories']) ?? 0).toList();
    List<FoodStat> foods(String key) => ((s[key] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .map((e) => FoodStat(thaiFoodName(e['food_name'] as String?, e['food_name_th']), (e['times'] as num).toInt(),
            toDouble(e['calories']) ?? 0))
        .toList();
    final byMeal = Map<String, dynamic>.from(s['by_meal'] ?? {});
    final mealParts = [
      for (final k in kMealThai.keys) (k, toDouble(byMeal[k]) ?? 0),
    ].where((p) => p.$2 > 0).toList();

    return [
      AppCard(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: StatTile(label: 'กินไปทั้งหมด', value: '${fmtInt(toDouble(s['total_calories']) ?? 0)} kcal')),
                Expanded(child: StatTile(label: 'เฉลี่ยต่อวัน', value: '${fmtInt(toDouble(s['average_per_day']) ?? 0)} kcal')),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('บันทึก $daysLogged วัน · เป้า ${fmtInt(goal)} kcal/วัน',
                  style: const TextStyle(fontSize: 12, color: kMuted)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _DayCount('เกินเป้า', (s['days_over'] as num?)?.toInt() ?? 0, kOrangeText, kOrangeBg)),
                const SizedBox(width: 8),
                Expanded(child: _DayCount('พอดี', (s['days_on_target'] as num?)?.toInt() ?? 0, kGreenText, kGreenBg)),
                const SizedBox(width: 8),
                Expanded(
                  child: _DayCount('ขาดเป้า', (s['days_under'] as num?)?.toInt() ?? 0, const Color(0xFF1A56C4),
                      const Color(0xFFEAF1FE)),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader('แคลอรี่รายวัน'),
            const SizedBox(height: 12),
            CalorieBars(values: daily, goal: goal, height: 130, highlightLast: _isCurrentMonth ? 1 : null),
            const SizedBox(height: 6),
            Row(
              children: [
                const Text('1', style: TextStyle(fontSize: 12, color: kMuted)),
                const Spacer(),
                Text('${daily.length}', style: const TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _RankCard(
        title: 'เมนูที่กินบ่อยที่สุด',
        items: foods('most_frequent'),
        valueOf: (f) => f.times.toDouble(),
        labelOf: (f) => '${f.times} ครั้ง',
      ),
      const SizedBox(height: 14),
      _RankCard(
        title: 'เมนูที่ให้แคลอรี่รวมมากที่สุด',
        items: foods('most_calories'),
        valueOf: (f) => f.calories,
        labelOf: (f) => '${fmtInt(f.calories)} kcal',
      ),
      const SizedBox(height: 14),
      if (mealParts.isNotEmpty) ...[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader('แคลอรี่แยกตามมื้อ'),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 14,
                  child: Row(
                    children: [
                      for (final p in mealParts)
                        Expanded(
                          flex: (p.$2 * 1000).round().clamp(1, 1000).toInt(),
                          child: Container(color: kMealColors[p.$1]),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (final p in mealParts) LegendDot(kMealColors[p.$1]!, '${kMealThai[p.$1]} ${(p.$2 * 100).round()}%'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
      _WeightCard(
        points: _weights,
        month: _month,
        span: _weightSpan,
        isCurrentMonth: _isCurrentMonth,
        target: (AppState.instance.profile?['target_weight'] as num?)?.toDouble(),
        targetReached: AppState.instance.profile?['target_reached'] == true,
        onSpanChanged: _setWeightSpan,
      ),
    ];
  }
}

class FoodStat {
  final String name;
  final int times;
  final double calories;
  const FoodStat(this.name, this.times, this.calories);
}

class WeightPoint {
  final DateTime at;
  final double kg;
  const WeightPoint(this.at, this.kg);
}

class _DayCount extends StatelessWidget {
  final String label;
  final int days;
  final Color fg;
  final Color bg;
  const _DayCount(this.label, this.days, this.fg, this.bg);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Text('$days วัน', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: fg)),
          Text(label, style: TextStyle(fontSize: 12, color: fg)),
        ],
      ),
    );
  }
}

class _RankCard extends StatelessWidget {
  final String title;
  final List<FoodStat> items;
  final double Function(FoodStat) valueOf;
  final String Function(FoodStat) labelOf;
  const _RankCard({required this.title, required this.items, required this.valueOf, required this.labelOf});

  @override
  Widget build(BuildContext context) {
    final maxValue = items.map(valueOf).fold<double>(0.0, (a, b) => a > b ? a : b);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kMuted)),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(items[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kInk)),
                          ),
                          Text(labelOf(items[i]), style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: maxValue <= 0 ? 0 : valueOf(items[i]) / maxValue,
                          minHeight: 8,
                          backgroundColor: const Color(0xFFEEF2F6),
                          color: i == 0 ? kGreenDark : kGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

const _thaiShortMonths = [
  'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
];

String _dayMonth(DateTime d) => '${d.day} ${_thaiShortMonths[d.month - 1]}';

/// ข้อความสรุปเหนือกราฟ: น้ำหนักตอนนี้ เปลี่ยนไปเท่าไหร่ และห่างเป้าเท่าไหร่
class _WeightSummary extends StatelessWidget {
  final List<WeightPoint> daily;
  final double? target;
  final bool targetReached;
  const _WeightSummary({required this.daily, this.target, this.targetReached = false});

  static const _reachedMarginKg = 0.5; // เท่ากับ REACHED_MARGIN_KG ของ backend

  @override
  Widget build(BuildContext context) {
    final now = daily.last.kg;
    final change = now - daily.first.kg;
    final String trend;
    if (daily.length < 2) {
      trend = '';
    } else if (change.abs() < 0.05) {
      trend = ' · เท่าเดิมตั้งแต่ ${_dayMonth(daily.first.at)}';
    } else {
      trend = ' · ${change < 0 ? 'ลดลง' : 'เพิ่มขึ้น'} ${change.abs().toStringAsFixed(1)} กก. ตั้งแต่ ${_dayMonth(daily.first.at)}';
    }
    final t = target;
    final reached = t != null && (targetReached || (now - t).abs() <= _reachedMarginKg);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(TextSpan(children: [
          TextSpan(
              text: 'ตอนนี้ ${now.toStringAsFixed(1)} กก.',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
          TextSpan(text: trend, style: const TextStyle(fontSize: 13, color: kMuted)),
        ])),
        if (t == null) ...[
          const SizedBox(height: 2),
          const Text('ยังไม่ได้ตั้งน้ำหนักเป้าหมาย ตั้งได้ที่หน้าโปรไฟล์ → ร่างกายและเป้าหมาย',
              style: TextStyle(fontSize: 12, color: kMuted)),
        ] else ...[
          const SizedBox(height: 2),
          Text(
            reached
                ? '🎯 ถึงเป้าแล้ว (${fmtKg(t)} กก.)'
                : '🎯 อีก ${(now - t).abs().toStringAsFixed(1)} กก. ถึงเป้า (${fmtKg(t)} กก.)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: reached ? kGreenText : kOrangeText),
          ),
        ],
      ],
    );
  }
}

/// กราฟที่แตะจุดเพื่อดูค่าได้
class _WeightChart extends StatefulWidget {
  final List<WeightPoint> points;
  final DateTime start;
  final DateTime end;
  final List<(DateTime, String)> labels;
  final double? target;
  final bool weekly; // จุด = ค่าเฉลี่ยรายสัปดาห์
  const _WeightChart({
    required this.points,
    required this.start,
    required this.end,
    required this.labels,
    required this.weekly,
    this.target,
  });

  @override
  State<_WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<_WeightChart> {
  int? _selected;

  @override
  void didUpdateWidget(_WeightChart old) {
    super.didUpdateWidget(old);
    if (old.points != widget.points) _selected = null;
  }

  String _tooltip(WeightPoint p) {
    if (!widget.weekly) return '${_dayMonth(p.at)} · ${p.kg.toStringAsFixed(1)} กก.';
    final monday = p.at.subtract(Duration(days: p.at.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    final range = monday.month == sunday.month
        ? '${monday.day}–${_dayMonth(sunday)}'
        : '${_dayMonth(monday)}–${_dayMonth(sunday)}';
    return 'สัปดาห์ $range · เฉลี่ย ${p.kg.toStringAsFixed(1)} กก.';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final painter = _WeightChartPainter(
          points: widget.points,
          start: widget.start,
          end: widget.end,
          labels: widget.labels,
          target: widget.target,
          selected: _selected,
          tooltip: _selected == null ? null : _tooltip(widget.points[_selected!]),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final i = painter.nearestIndex(d.localPosition.dx, box.maxWidth);
            setState(() => _selected = (i == _selected) ? null : i);
          },
          child: SizedBox(height: 190, width: double.infinity, child: CustomPaint(painter: painter)),
        );
      },
    );
  }
}

class _WeightCard extends StatelessWidget {
  final List<WeightPoint> points; // น้ำหนักทุกครั้งในช่วงที่เลือก
  final DateTime month; // เดือนสุดท้ายของกราฟ
  final int span; // 1, 3 หรือ 6 เดือน
  final bool isCurrentMonth;
  final double? target; // น้ำหนักเป้าหมาย (null = ไม่ได้ตั้ง)
  final bool targetReached;
  final ValueChanged<int> onSpanChanged;
  const _WeightCard({
    required this.points,
    required this.month,
    required this.span,
    required this.isCurrentMonth,
    required this.onSpanChanged,
    this.target,
    this.targetReached = false,
  });

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// 1 จุดต่อวัน = น้ำหนักล่าสุดของวันนั้น (กรอกหลายครั้งในวันเดียวไม่ทำให้กราฟขึ้นลงถี่)
  static List<WeightPoint> dailyLast(List<WeightPoint> points) {
    final sorted = [...points]..sort((a, b) => a.at.compareTo(b.at));
    final byDay = <DateTime, WeightPoint>{};
    for (final p in sorted) {
      byDay[_day(p.at)] = WeightPoint(_day(p.at), p.kg);
    }
    return byDay.values.toList();
  }

  /// 1 จุดต่อสัปดาห์ (จันทร์-อาทิตย์) = ค่าเฉลี่ยของน้ำหนักรายวันในสัปดาห์นั้น วางไว้กลางสัปดาห์
  static List<WeightPoint> weeklyAverage(List<WeightPoint> daily) {
    final byWeek = <DateTime, List<double>>{};
    for (final p in daily) {
      final monday = p.at.subtract(Duration(days: p.at.weekday - 1));
      byWeek.putIfAbsent(monday, () => []).add(p.kg);
    }
    final weeks = byWeek.keys.toList()..sort();
    return [
      for (final w in weeks)
        WeightPoint(w.add(const Duration(days: 3)), byWeek[w]!.reduce((a, b) => a + b) / byWeek[w]!.length),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final daily = dailyLast(points);
    final shown = span == 1 ? daily : weeklyAverage(daily);
    final start = DateTime(month.year, month.month - span + 1);
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    // เดือนปัจจุบัน: แกน x ถึงวันนี้ (อย่างน้อย 7 วัน) จุดจะไม่กองอยู่ซ้าย
    final today = _day(DateTime.now());
    var end = isCurrentMonth && today.isBefore(monthEnd) ? today : monthEnd;
    if (end.difference(start).inDays < 7) end = start.add(const Duration(days: 7));

    final labels = <(DateTime, String)>[
      if (span == 1)
        for (var d = 1; d <= end.day; d += 7) (DateTime(month.year, month.month, d), _dayMonth(DateTime(month.year, month.month, d)))
      else
        for (var i = 0; i < span; i++)
          (DateTime(start.year, start.month + i), _thaiShortMonths[DateTime(start.year, start.month + i).month - 1]),
    ];

    final weekly = span > 1;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            'น้ำหนัก',
            // ปุ่มเล็กแสดงช่วงที่เลือก กดแล้วค่อยมีรายการให้เลือก
            trailing: PopupMenuButton<int>(
              tooltip: 'เลือกช่วงเวลา',
              initialValue: span,
              onSelected: onSpanChanged,
              itemBuilder: (context) => [
                for (final m in const [1, 3, 6]) PopupMenuItem(value: m, child: Text('$m เดือน')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$span เดือน', style: const TextStyle(fontSize: 13, color: kGreenText, fontWeight: FontWeight.w600)),
                    const Icon(Icons.arrow_drop_down, color: kGreenText, size: 20),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          if (daily.isEmpty)
            Text(
              span == 1
                  ? 'เดือนนี้ยังไม่มีการเปลี่ยนน้ำหนัก แก้น้ำหนักได้ที่หน้าโปรไฟล์ → ร่างกายและเป้าหมาย'
                  : 'ช่วงนี้ยังไม่มีข้อมูลน้ำหนัก',
              style: const TextStyle(fontSize: 13, color: kMuted, height: 1.5),
            )
          else ...[
            _WeightSummary(daily: daily, target: target, targetReached: targetReached),
            if (shown.length >= 2) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(weekly ? 'จุดละ 1 สัปดาห์ (ค่าเฉลี่ย) · แตะจุดเพื่อดูค่า' : 'แตะจุดเพื่อดูค่า',
                    style: const TextStyle(fontSize: 11, color: kMuted)),
              ),
              const SizedBox(height: 10),
              _WeightChart(points: shown, start: start, end: end, labels: labels, target: target, weekly: weekly),
            ] else
              // ข้อมูลยังไม่พอวาดกราฟ: บอกผู้ใช้ว่าต้องมีอะไรเพิ่ม
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  weekly
                      ? 'ยังไม่มีกราฟ $span เดือน เพราะน้ำหนักที่บันทึกยังอยู่ในสัปดาห์เดียว '
                          'ต้องมีอย่างน้อย 2 สัปดาห์ ระหว่างนี้ดูแบบ 1 เดือนได้'
                      : 'ยังไม่มีกราฟ เพราะเดือนนี้บันทึกน้ำหนักวันเดียว ต้องมีอย่างน้อย 2 วัน',
                  style: const TextStyle(fontSize: 13, color: kMuted, height: 1.5),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// กราฟน้ำหนัก: แกน x = เวลาจริง (start ถึง end), แกน y = กก. มีเส้นตาราง 3 เส้น
class _WeightChartPainter extends CustomPainter {
  final List<WeightPoint> points; // เรียงตามเวลา
  final DateTime start;
  final DateTime end;
  final List<(DateTime, String)> labels; // ป้ายแกน x
  final double? target;
  final int? selected; // จุดที่แตะ
  final String? tooltip; // ข้อความของจุดที่แตะ
  _WeightChartPainter({
    required this.points,
    required this.start,
    required this.end,
    required this.labels,
    this.target,
    this.selected,
    this.tooltip,
  });

  static const _leftGutter = 50.0; // ที่วางตัวเลข "64 กก."
  static const _rightPad = 14.0; // เว้นขวาให้ป้ายวันที่สุดท้าย
  static const _bottomGutter = 20.0; // ที่วางป้ายแกน x
  static const _topPad = 34.0; // ที่วางกล่องค่าของจุดที่แตะ
  static const _minSpanKg = 4.0; // ช่วงแกน y อย่างน้อย 4 กก. (เปลี่ยนนิดเดียวจะไม่ดูเหมือนกระโดด)

  static const _gridColor = Color(0xFFEDF1F5);
  static const _axisColor = Color(0xFFCBD5E1);

  /// ช่วงแกน y เป็นเลขจำนวนเต็ม คู่ (ค่ากลางเป็นจำนวนเต็มด้วย) และกว้างอย่างน้อย _minSpanKg
  (double, double) _range() {
    final values = [for (final p in points) p.kg, ?target];
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if (hi - lo < _minSpanKg) {
      final mid = (hi + lo) / 2;
      lo = mid - _minSpanKg / 2;
      hi = mid + _minSpanKg / 2;
    }
    lo = lo.floorToDouble();
    hi = hi.ceilToDouble();
    if ((hi - lo) % 2 != 0) hi += 1;
    return (lo, hi);
  }

  void _text(Canvas canvas, String text, Offset at,
      {TextAlign align = TextAlign.left, Color color = kMuted, FontWeight weight = FontWeight.w400}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: 11, color: color, fontWeight: weight)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => at.dx - tp.width,
      TextAlign.center => at.dx - tp.width / 2,
      _ => at.dx,
    };
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  double _xOf(DateTime t, double width) {
    final totalHours = math.max(1, end.difference(start).inHours);
    final plotWidth = width - _leftGutter - _rightPad;
    return _leftGutter + (t.difference(start).inHours / totalHours).clamp(0.0, 1.0) * plotWidth;
  }

  /// จุดที่ใกล้ตำแหน่งที่แตะที่สุด (แนวนอน)
  int nearestIndex(double dx, double width) {
    var best = 0;
    for (var i = 1; i < points.length; i++) {
      if ((_xOf(points[i].at, width) - dx).abs() < (_xOf(points[best].at, width) - dx).abs()) best = i;
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final (lo, hi) = _range();
    final chart = Rect.fromLTRB(_leftGutter, _topPad, size.width - _rightPad, size.height - _bottomGutter);
    double yOf(double kg) => chart.bottom - (kg - lo) / (hi - lo) * chart.height;
    double xOf(DateTime t) => _xOf(t, size.width);

    // แกน y: เส้นตารางจาง 3 เส้น + ตัวเลข กก.
    final grid = Paint()
      ..color = _gridColor
      ..strokeWidth = 1;
    for (final v in [lo, (lo + hi) / 2, hi]) {
      final y = yOf(v);
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
      _text(canvas, '${fmtKg(v)} กก.', Offset(chart.left - 6, y), align: TextAlign.right);
    }

    // แกน x: เส้นฐาน + ป้าย (วันที่ หรือ ชื่อเดือน)
    canvas.drawLine(
        Offset(chart.left, chart.bottom),
        Offset(chart.right, chart.bottom),
        Paint()
          ..color = _axisColor
          ..strokeWidth = 1);
    for (final (at, text) in labels) {
      if (at.isAfter(end)) continue;
      _text(canvas, text, Offset(xOf(at), chart.bottom + 11), align: TextAlign.center);
    }

    // เส้นประน้ำหนักเป้าหมาย
    double? targetY;
    if (target != null) {
      targetY = yOf(target!);
      final dash = Paint()
        ..color = kOrangeText
        ..strokeWidth = 2;
      for (var x = chart.left; x < chart.right; x += 10) {
        canvas.drawLine(Offset(x, targetY), Offset(math.min(x + 5, chart.right), targetY), dash);
      }
      _text(canvas, 'เป้า ${fmtKg(target!)} กก.', Offset(chart.left + 4, targetY - 9),
          color: kOrangeText, weight: FontWeight.w600);
    }

    // เส้นน้ำหนัก
    final offsets = [for (final p in points) Offset(xOf(p.at), yOf(p.kg))];
    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (final o in offsets.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = kGreenDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    final dot = Paint()..color = kGreenDark;
    final radius = points.length > 40 ? 2.5 : 3.5;
    for (final o in offsets) {
      canvas.drawCircle(o, radius + 1, Paint()..color = Colors.white);
      canvas.drawCircle(o, radius, dot);
    }

    // ตัวเลขของจุดล่าสุด: ไว้ด้านบน ถ้าจะทับเส้นเป้า (หรือชนขอบบน) ย้ายไปด้านล่าง
    final lastO = offsets.last;
    var labelY = lastO.dy - 12;
    if ((targetY != null && (labelY - targetY).abs() < 9) || labelY < 4) labelY = lastO.dy + 13;
    final nearRight = lastO.dx > chart.right - 24;
    if (selected != points.length - 1) {
      _text(canvas, points.last.kg.toStringAsFixed(1), Offset(nearRight ? lastO.dx + 4 : lastO.dx, labelY),
          align: nearRight ? TextAlign.right : TextAlign.center, color: kGreenText, weight: FontWeight.w700);
    }

    // กล่องค่าของจุดที่แตะ
    final i = selected;
    if (i != null && i < offsets.length && tooltip != null) {
      final o = offsets[i];
      canvas.drawLine(Offset(o.dx, chart.top), Offset(o.dx, chart.bottom),
          Paint()
            ..color = _axisColor
            ..strokeWidth = 1);
      canvas.drawCircle(o, 6, Paint()..color = kGreenDark);
      final tp = TextPainter(
        text: TextSpan(text: tooltip, style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = tp.width + 16;
      final h = tp.height + 10;
      final double left = (o.dx - w / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
      final box = RRect.fromRectAndRadius(Rect.fromLTWH(left, 2, w, h), const Radius.circular(8));
      canvas.drawRRect(box, Paint()..color = kInk);
      tp.paint(canvas, Offset(left + 8, 2 + 5));
    }
  }

  @override
  bool shouldRepaint(_WeightChartPainter old) =>
      old.points != points ||
      old.target != target ||
      old.start != start ||
      old.end != end ||
      old.selected != selected;
}
