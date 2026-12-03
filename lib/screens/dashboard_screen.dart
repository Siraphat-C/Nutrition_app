import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/foods.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';
import 'exercise_sheet.dart';
import 'setup_screen.dart';

/// สีของแต่ละมื้อ ใช้ร่วมกันหลายหน้า
const Map<String, Color> kMealColors = {
  'breakfast': kBlue,
  'lunch': kGreen,
  'dinner': kPurple,
  'snack': kOrange,
};

class DashboardScreen extends StatelessWidget {
  final VoidCallback onScan;
  final VoidCallback onOpenMonth;
  const DashboardScreen({super.key, required this.onScan, required this.onOpenMonth});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final goal = app.dailyGoal ?? 0;
        final eaten = app.todayCalories;
        final burned = app.todayBurned;
        // ออกกำลังกายแล้วกินได้เพิ่มตามที่เผาผลาญ (เป้าวันนี้ = เป้า + เผาผลาญ)
        final budget = goal + burned;
        final left = budget - eaten;
        final now = DateTime.now();
        return RefreshIndicator(
          color: kGreenDark,
          onRefresh: () async {
            try {
              await app.refreshMe();
              await app.refreshToday();
            } catch (e) {
              if (context.mounted) showApiError(context, e);
            }
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _Header(name: app.username, date: fmtThaiDate(now), goal: app.profile?['goal'] as String?),
              const SizedBox(height: 14),
              _TodayCard(goal: goal, eaten: eaten, burned: burned, left: left, app: app),
              const SizedBox(height: 14),
              _Alerts(app: app),
              const SizedBox(height: 14),
              ExerciseCard(app: app),
              const SizedBox(height: 14),
              _Last7Days(goal: goal, days: app.last7),
              const SizedBox(height: 14),
              _BodyCard(app: app),
              const SizedBox(height: 14),
              _TodayMeals(meals: app.todayMeals, onScan: onScan, onOpenMonth: onOpenMonth),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final String name;
  final String date;
  final String? goal;
  const _Header({required this.name, required this.date, required this.goal});

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greet = hour < 12 ? 'สวัสดีตอนเช้า' : (hour < 17 ? 'สวัสดีตอนบ่าย' : 'สวัสดีตอนเย็น');
    final goalText = switch (goal) {
      'lose' => 'เป้าหมาย: ลดน้ำหนัก',
      'gain' => 'เป้าหมาย: เพิ่มน้ำหนัก',
      _ => 'เป้าหมาย: รักษาน้ำหนัก',
    };
    final target = targetText(AppState.instance.profile ?? const {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(date, style: const TextStyle(fontSize: 13, color: kMuted)),
        const SizedBox(height: 2),
        Text('$greet, $name',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kInk)),
        const SizedBox(height: 2),
        Text(target == null ? goalText : '$goalText · $target',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kGreenText)),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  final double goal;
  final double eaten;
  final double burned;
  final double left;
  final AppState app;
  const _TodayCard({
    required this.goal,
    required this.eaten,
    required this.burned,
    required this.left,
    required this.app,
  });

  @override
  Widget build(BuildContext context) {
    final budget = goal + burned;
    final over = left < 0;
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            children: [
              CalorieRing(eaten: eaten, goal: budget, size: 156),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(over ? 'กินเกินไปแล้ว' : 'เหลือกินได้อีก',
                        style: const TextStyle(fontSize: 15, color: kMuted)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('${fmtInt(left.abs())} kcal',
                          style: TextStyle(
                              fontSize: 34, fontWeight: FontWeight.w800, color: over ? kOrangeText : kGreenText)),
                    ),
                    const SizedBox(height: 8),
                    // สูตรแบบอ่านง่าย: เป้า + ออกกำลังกาย − กินไปแล้ว = เหลือ
                    // ทุกบรรทัดอยู่บรรทัดเดียว จอแคบจะย่อตัวอักษรทั้งกลุ่มเท่ากันแทนการตัดบรรทัด
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SumRow('เป้าวันนี้', fmtInt(goal)),
                          if (burned > 0) _SumRow('+ ออกกำลังกาย', fmtInt(burned)),
                          _SumRow('− กินไปแล้ว', fmtInt(eaten)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _MealBar(goal: budget, app: app),
        ],
      ),
    );
  }
}

class _SumRow extends StatelessWidget {
  final String label;
  final String value;
  const _SumRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 14, color: Color(0xFF475569), height: 1.5);
    // ความกว้างคงที่ทุกบรรทัด ตัวเลขชิดขวาตรงกัน (FittedBox ด้านนอกย่อทั้งกลุ่มเมื่อจอแคบ)
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 118, child: Text(label, maxLines: 1, softWrap: false, style: style)),
        SizedBox(
          width: 64,
          child: Text(value,
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.right,
              style: style.copyWith(fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _MealBar extends StatelessWidget {
  final double goal;
  final AppState app;
  const _MealBar({required this.goal, required this.app});

  @override
  Widget build(BuildContext context) {
    final total = goal <= 0 ? 1.0 : goal;
    final parts = [
      for (final m in kMealThai.keys) (m, app.caloriesForMeal(m)),
    ];
    final eaten = parts.fold(0.0, (s, p) => s + p.$2);
    final restFlex = ((total - eaten).clamp(0.0, total) / total * 1000).round();
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (final p in parts)
                  if (p.$2 > 0) Expanded(flex: (p.$2 / total * 1000).round().clamp(1, 100000).toInt(), child: Container(color: kMealColors[p.$1])),
                if (restFlex > 0) Expanded(flex: restFlex, child: Container(color: const Color(0xFFEEF2F6))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final p in parts) LegendDot(kMealColors[p.$1]!, '${kMealThai[p.$1]} ${fmtInt(p.$2)}'),
          ],
        ),
      ],
    );
  }
}

/// การ์ดเตือนสุขภาพ จาก /api/dashboard/alerts
class _Alerts extends StatelessWidget {
  final AppState app;
  const _Alerts({required this.app});

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      if (app.dashboardError != null)
        AlertCard(level: AlertLevel.info, title: 'โหลดการแจ้งเตือนไม่ได้', detail: app.dashboardError!),
      for (final a in app.alerts)
        AlertCard(level: alertLevelFrom(a.level), title: a.title, detail: a.detail),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('การแจ้งเตือน'),
        const SizedBox(height: 10),
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          cards[i],
        ],
      ],
    );
  }
}

class _Last7Days extends StatelessWidget {
  final double goal;
  final List<DayTotal> days;
  const _Last7Days({required this.goal, required this.days});

  static const _weekday = ['จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.', 'อา.'];

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();
    final values = days.map((d) => d.calories).toList();
    final labels = [
      for (var i = 0; i < days.length; i++) i == days.length - 1 ? 'วันนี้' : _weekday[days[i].date.weekday - 1],
    ];
    final past = values.take(values.length - 1).where((c) => c > 0).toList();
    final avg = past.isEmpty ? 0.0 : past.reduce((a, b) => a + b) / past.length;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('7 วันล่าสุด'),
          const SizedBox(height: 4),
          Text(
            past.isEmpty
                ? 'ยังไม่มีบันทึกย้อนหลัง'
                : 'เฉลี่ย ${fmtInt(avg)} kcal/วัน หักออกกำลังกายแล้ว (เฉพาะวันที่บันทึก ไม่รวมวันนี้)',
            style: const TextStyle(fontSize: 12, color: kMuted),
          ),
          const SizedBox(height: 14),
          CalorieBars(values: values, labels: labels, goal: goal <= 0 ? 2000 : goal, highlightLast: 1),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              LegendDot(kOrange, 'เกินเป้า'),
              LegendDot(kGreen, 'ไม่เกินเป้า'),
              LegendDot(Color(0xFFCBD5E1), 'วันนี้ (ยังไม่จบวัน)'),
            ],
          ),
        ],
      ),
    );
  }
}

class _BodyCard extends StatelessWidget {
  final AppState app;
  const _BodyCard({required this.app});

  @override
  Widget build(BuildContext context) {
    final weight = (app.profile?['weight'] as num?)?.toDouble();
    final bmi = app.bmi;
    final cat = bmi == null ? null : bmiCategory(bmi);
    return AppCard(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatTile(
                  label: 'น้ำหนัก',
                  value: weight == null ? '-' : '${weight.toStringAsFixed(1)} กก.',
                ),
              ),
              Container(width: 1, height: 64, color: kBorder, margin: const EdgeInsets.symmetric(horizontal: 12)),
              Expanded(
                child: StatTile(
                  label: 'BMI',
                  value: bmi == null ? '-' : bmi.toStringAsFixed(1),
                  sub: cat?.label,
                  subColor: cat?.color,
                ),
              ),
            ],
          ),
          if (_TargetProgress.of(app.profile) != null) ...[
            const Divider(height: 24, color: Color(0xFFF1F5F9)),
            _TargetProgress.of(app.profile)!,
          ],
          if (app.profile?['target_reached'] == true && app.profile?['target_weight'] != null) ...[
            const SizedBox(height: 12),
            _TargetReachedCard(app: app),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _updateWeight(context, weight),
              icon: const Icon(Icons.monitor_weight_outlined),
              label: const Text('อัปเดตน้ำหนัก'),
            ),
          ),
          const SizedBox(height: 6),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('ใช้วาดกราฟ แจ้งเตือนน้ำหนักลด/ขึ้นเร็ว และคำนวณความคืบหน้าสู่เป้าหมาย',
                style: TextStyle(fontSize: 12, color: kMuted)),
          ),
        ],
      ),
    );
  }

  /// อัปเดตน้ำหนักอย่างเดียว (ส่งแค่ weight: เป้าหมายและวันครบกำหนดเดิมไม่เปลี่ยน)
  Future<void> _updateWeight(BuildContext context, double? current) async {
    final wasReached = AppState.instance.profile?['target_reached'] == true;
    final saved = await showDialog<bool>(context: context, builder: (_) => _WeightDialog(current: current));
    if (saved != true || !context.mounted) return;
    // ลดเร็วเกินไปเมื่อเทียบกับครั้งก่อน: เตือนทันที (ไม่ต้องรอดูที่การแจ้งเตือน)
    final last = AppState.instance.profile?['last_weight_change'];
    final change = last is Map ? (last['kg'] as num?)?.toDouble() : null;
    final days = last is Map ? (last['days'] as num?)?.toInt() ?? 0 : 0;
    final speed = change == null ? null : weightLossSpeed(change, days);
    // เพิ่งถึงเป้าจากการอัปเดตครั้งนี้: หน้าต่าง "ถึงเป้าแล้ว" (รวมคำเตือนลดเร็วไว้ในหน้าต่างเดียว)
    final p = AppState.instance.profile;
    if (!wasReached && p?['target_reached'] == true && p?['target_weight'] != null) {
      await _showTargetReached(context, p!, speed);
      return;
    }
    if (change == null || speed == null) {
      showSnack(context, 'อัปเดตน้ำหนักแล้ว');
      return;
    }
    final (danger, perWeek) = speed;
    final kg = change.abs();
    final when = days == 0 ? 'ในวันเดียวกัน' : 'ใน $days วัน';
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: danger ? kRedText : kOrangeText, size: 36),
        title: Text(danger ? 'น้ำหนักลดเร็วเกินไป' : 'น้ำหนักลดเร็วกว่าที่แนะนำ'),
        content: Text(
          'ลดลง ${fmtKg(kg)} กก. $when '
          '(เท่ากับประมาณ ${perWeek.toStringAsFixed(1)} กก./สัปดาห์)\n\n'
          '${danger ? 'ลดเกิน 1.4 กก./สัปดาห์ เสี่ยงนิ่วในถุงน้ำดี เสียกล้ามเนื้อ และขาดสารอาหาร '
              'กินให้ถึงเป้าแคลอรี่ทุกวัน ถ้ายังลดเร็วแบบนี้ควรปรึกษาแพทย์' : 'ไม่ควรลดเกิน 1 กก./สัปดาห์ ลองกินให้ใกล้เป้าแคลอรี่มากขึ้น'}\n\n'
          'ถ้าใส่น้ำหนักผิด กดอัปเดตน้ำหนักใหม่ได้',
          style: const TextStyle(height: 1.5),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('เข้าใจแล้ว'))],
      ),
    );
  }

  /// ถึงเป้าแล้ว: บอกผล ใช้เวลากี่สัปดาห์เทียบแผน แล้วพาไปเลือกแผนต่อ (ลด/เพิ่ม/รักษา)
  Future<void> _showTargetReached(BuildContext context, Map<String, dynamic> p, (bool, double)? speed) async {
    final target = (p['target_weight'] as num).toDouble();
    final now = (p['weight'] as num?)?.toDouble() ?? target;
    final prog = p['target_progress'];
    final start = prog is Map ? (prog['start_weight'] as num?)?.toDouble() : null;
    final setAt = DateTime.tryParse('${p['target_set_at']}');
    final due = DateTime.tryParse('${p['target_date']}');
    final today = DateTime.now();
    final usedDays = setAt == null ? null : DateTime(today.year, today.month, today.day).difference(setAt).inDays;
    final plannedWeeks = (setAt == null || due == null) ? null : (due.difference(setAt).inDays / 7).ceil();
    final usedWeeks = usedDays == null ? null : (usedDays / 7).ceil().clamp(1, 999);
    final plan = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ปิด',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (c, a1, a2) => _TargetReachedDialog(
        losing: p['goal'] == 'lose',
        start: start,
        now: now,
        target: target,
        usedWeeks: usedWeeks,
        earlyWeeks: (plannedWeeks != null && usedWeeks != null && plannedWeeks > usedWeeks)
            ? plannedWeeks - usedWeeks
            : null,
        speed: speed,
      ),
      // เด้งขึ้นจากเล็กไปใหญ่
      transitionBuilder: (c, anim, a2, child) => ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      ),
    );
    if (plan == true && context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen(editing: true)));
    }
  }
}

/// หน้าต่างฉลองถึงเป้า: หัวสีเขียวมีพลุกระดาษ ถ้วยรางวัลเด้ง ตัวเลขนับขึ้น
class _TargetReachedDialog extends StatefulWidget {
  final bool losing;
  final double? start;
  final double now;
  final double target;
  final int? usedWeeks;
  final int? earlyWeeks;
  final (bool, double)? speed;
  const _TargetReachedDialog({
    required this.losing,
    required this.start,
    required this.now,
    required this.target,
    required this.usedWeeks,
    required this.earlyWeeks,
    required this.speed,
  });

  @override
  State<_TargetReachedDialog> createState() => _TargetReachedDialogState();
}

class _TargetReachedDialogState extends State<_TargetReachedDialog> with TickerProviderStateMixin {
  // พลุกระดาษในส่วนหัว: ร่วงวนต่อเนื่องตลอดที่หน้าต่างเปิด (ไม่ค้างกลางจอ)
  late final _confetti = AnimationController(vsync: this, duration: const Duration(milliseconds: 4000))..repeat();
  late final _trophy = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  // ปืนพลุกระดาษ 2 มุมจอ: ยิงทุก 3.6 วินาที
  late final _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..repeat();
  late final _pieces = _Confetti.random(70);
  late final _burstPieces = _BurstPiece.random(90);

  @override
  void dispose() {
    _confetti.dispose();
    _trophy.dispose();
    _burst.dispose();
    super.dispose();
  }

  /// แตะถ้วยรางวัล = ยิงพลุอีกรอบ
  void _celebrateAgain() {
    _trophy.forward(from: 0);
    _burst
      ..reset()
      ..repeat();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final changed = w.start == null ? null : (w.start! - w.now).abs();
    final fast = w.speed;
    return Stack(
      children: [
        Center(child: _card(w, changed, fast)),
        // ปืนพลุกระดาษ: พุ่งจากมุมล่างซ้าย/ขวาของจอ ทับหน้าต่าง (แตะทะลุได้)
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _burst,
              builder: (_, _) => CustomPaint(painter: _BurstPainter(_burstPieces, _burst.value)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(_TargetReachedDialog w, double? changed, (bool, double)? fast) {
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ส่วนหัว: ไล่สีเขียว + พลุกระดาษ + ถ้วยรางวัล
                SizedBox(
                  height: 190,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF34D399), kGreenDark],
                            ),
                          ),
                          child: AnimatedBuilder(
                            animation: _confetti,
                            builder: (_, _) => CustomPaint(painter: _ConfettiPainter(_pieces, _confetti.value)),
                          ),
                        ),
                      ),

                      Align(
                        alignment: const Alignment(0, -0.15),
                        child: GestureDetector(
                          onTap: _celebrateAgain,
                          child: ScaleTransition(
                            scale: CurvedAnimation(parent: _trophy, curve: Curves.elasticOut),
                            child: Container(
                              width: 92,
                              height: 92,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6)),
                                ],
                              ),
                              child: const Icon(Icons.emoji_events_rounded, size: 56, color: Color(0xFFF5B301)),
                            ),
                          ),
                        ),
                      ),
                      const Align(
                        alignment: Alignment(0, 0.88),
                        child: Text('ถึงเป้าหมายแล้ว!',
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (w.start != null)
                        Text(
                          '${fmtKg(w.start!)} → ${fmtKg(w.now)} กก.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kMuted),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (changed != null)
                            _Stat(label: w.losing ? 'ลดไป' : 'เพิ่มขึ้น', value: changed, unit: 'กก.', decimals: 1),
                          if (w.usedWeeks != null)
                            _Stat(label: 'ใช้เวลา', value: w.usedWeeks!.toDouble(), unit: 'สัปดาห์'),
                          if (w.earlyWeeks != null)
                            _Stat(label: 'เร็วกว่าแผน', value: w.earlyWeeks!.toDouble(), unit: 'สัปดาห์'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'แอปเปลี่ยนเป็นแคลอรี่แบบรักษาน้ำหนักให้แล้ว เลือกแผนต่อไปได้เลย',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: kMuted, height: 1.4),
                      ),
                      if (fast != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: fast.$1 ? kRedBg : kOrangeBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.health_and_safety_outlined, size: 20, color: fast.$1 ? kRedText : kOrangeText),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'ช่วงที่ผ่านมาลดเร็ว ${fast.$2.toStringAsFixed(1)} กก./สัปดาห์ '
                                  '${fast.$1 ? '(เกิน 1.4 กก./สัปดาห์ เสี่ยงต่อสุขภาพ)' : '(เกินที่แนะนำ 1 กก./สัปดาห์)'} '
                                  'ต่อไปค่อย ๆ ลดหรือรักษาน้ำหนักจะปลอดภัยกว่า',
                                  style: TextStyle(fontSize: 13, height: 1.4, color: fast.$1 ? kRedText : kOrangeText),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(context, true),
                        icon: const Icon(Icons.flag_rounded),
                        label: const Text('เลือกแผนต่อไป'),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('ไว้ทีหลัง'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

/// ตัวเลขสรุป นับขึ้นจาก 0 ตอนเปิดหน้าต่าง
class _Stat extends StatelessWidget {
  final String label;
  final double value;
  final String unit;
  final int decimals;
  const _Stat({required this.label, required this.value, required this.unit, this.decimals = 0});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: kGreenBg, borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: kGreenText)),
            const SizedBox(height: 2),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text(
                v.toStringAsFixed(decimals),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: kGreenText),
              ),
            ),
            Text(unit, style: const TextStyle(fontSize: 12, color: kGreenText)),
          ],
        ),
      ),
    );
  }
}

/// พลุกระดาษ: ชิ้นสีสุ่ม ตกลงมาพร้อมหมุนและแกว่ง
class _Confetti {
  final double x, delay, speed, size, spin, sway;
  final Color color;
  const _Confetti(this.x, this.delay, this.speed, this.size, this.spin, this.sway, this.color);

  static const _colors = [Color(0xFFFFD166), Color(0xFFFF6B6B), Color(0xFF4D96FF), Colors.white, Color(0xFFB794F4)];

  static List<_Confetti> random(int n) {
    final r = math.Random();
    return [
      for (var i = 0; i < n; i++)
        _Confetti(
          r.nextDouble(),
          r.nextDouble(), // จุดเริ่ม (กระจายทั้งความสูง)
          // จำนวนรอบที่ตกต่อ 1 วงของ animation ต้องเป็นจำนวนเต็ม วนรอบใหม่แล้วชิ้นกระดาษจะไม่กระตุก
          (1 + r.nextInt(2)).toDouble(),
          5 + r.nextDouble() * 6,
          (r.nextInt(5) - 2).toDouble(), // จำนวนรอบที่หมุน (จำนวนเต็ม เหตุผลเดียวกัน)
          r.nextDouble() * 2 * math.pi,
          _colors[r.nextInt(_colors.length)],
        ),
    ];
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Confetti> pieces;
  final double t; // 0..1
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      // วนรอบ: ตกถึงล่างแล้วกลับขึ้นบนใหม่ ชิ้นที่เร็วไม่เท่ากันจึงไม่ตกพร้อมกัน
      final local = (t * p.speed + p.delay) % 1.0;
      final y = -20 + local * (size.height + 40);
      final x = p.x * size.width + math.sin((t * p.speed + p.delay) * 2 * math.pi * 2 + p.sway) * 12;
      paint.color = p.color.withValues(alpha: 0.9);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate((t * p.speed + p.delay) * p.spin * 2 * math.pi / p.speed);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55),
            const Radius.circular(1.5)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

class _WeightDialog extends StatefulWidget {
  final double? current;
  const _WeightDialog({this.current});

  @override
  State<_WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<_WeightDialog> {
  late final _ctrl = TextEditingController(text: widget.current == null ? '' : fmtKg(widget.current!));
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final w = double.tryParse(_ctrl.text.trim());
    if (w == null || w < 20 || w > 300) {
      setState(() => _error = 'น้ำหนักต้องอยู่ระหว่าง 20–300 กก.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppState.instance.saveProfile({'weight': w});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('อัปเดตน้ำหนัก'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: 'น้ำหนักวันนี้', suffixText: 'กก.', errorText: _error),
        onSubmitted: (_) => _busy ? null : _save(),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('บันทึก')),
      ],
    );
  }
}

/// ความคืบหน้าสู่น้ำหนักเป้าหมาย: เริ่ม → ตอนนี้ → เป้า และช้า/เร็วกว่าแผน (จาก target_progress ของ backend)
class _TargetProgress extends StatelessWidget {
  final double start;
  final double now;
  final double target;
  final double done;
  final double remaining;
  final int percent;
  final double behind;
  final bool reached;
  final int daysLeft;
  final double? lastKg;    // น้ำหนักครั้งล่าสุดเทียบครั้งก่อน (จาก weight_logs)
  final int? lastDays;
  const _TargetProgress({
    this.lastKg,
    this.lastDays,
    required this.start,
    required this.now,
    required this.target,
    required this.done,
    required this.remaining,
    required this.percent,
    required this.behind,
    required this.reached,
    required this.daysLeft,
  });

  static _TargetProgress? of(Map<String, dynamic>? profile) {
    final p = profile?['target_progress'];
    final target = (profile?['target_weight'] as num?)?.toDouble();
    final now = (profile?['weight'] as num?)?.toDouble();
    final days = (profile?['target_days_left'] as num?)?.toInt();
    if (p is! Map || target == null || now == null || days == null) return null;
    final last = profile?['last_weight_change'];
    return _TargetProgress(
      lastKg: last is Map ? (last['kg'] as num?)?.toDouble() : null,
      lastDays: last is Map ? (last['days'] as num?)?.toInt() : null,
      start: (p['start_weight'] as num).toDouble(),
      now: now,
      target: target,
      done: (p['done_kg'] as num).toDouble(),
      remaining: (p['remaining_kg'] as num).toDouble(),
      percent: (p['percent'] as num).toInt(),
      behind: (p['behind_kg'] as num).toDouble(),
      reached: p['reached'] == true,
      daysLeft: days,
    );
  }

  @override
  Widget build(BuildContext context) {
    final verb = target < start ? 'ลด' : 'เพิ่ม';
    final (String status, Color color) = reached
        ? ('ถึงน้ำหนักเป้าหมายแล้ว', kGreenText)
        : done < 0
            ? ('น้ำหนัก${verb == 'ลด' ? 'ขึ้น' : 'ลง'}สวนทางเป้า ${fmtKg(-done)} กก.', kRedText)
            : behind >= 0.5
                ? ('ช้ากว่าแผน ${fmtKg(behind)} กก. ลองกินให้ตรงเป้าแคลอรี่', kOrangeText)
                : behind <= -1.5   // เกณฑ์เดียวกับคำเตือนอันตรายของ backend (FAST_AHEAD_OF_PLAN_KG)
                    ? ('$verbเร็วกว่าแผน ${fmtKg(-behind)} กก. เร็วเกินไป กินให้ถึงเป้าแคลอรี่', kRedText)
                    : behind <= -0.5
                    ? ('เร็วกว่าแผน ${fmtKg(-behind)} กก.', kGreenText)
                    : ('เป็นไปตามแผน', kGreenText);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('เป้าหมาย ${fmtKg(target)} กก.',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
            ),
            Text(daysLeft > 0 ? 'อีก $daysLeft วัน' : 'ครบกำหนดแล้ว',
                style: const TextStyle(fontSize: 13, color: kMuted)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percent / 100,
            minHeight: 10,
            backgroundColor: const Color(0xFFEEF2F6),
            color: kGreen,
          ),
        ),
        const SizedBox(height: 8),
        Text('$verbไปแล้ว ${fmtKg(done <= 0 ? 0.0 : done)} กก. ($percent%) · เหลืออีก ${fmtKg(remaining)} กก.',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 2),
        Text('เริ่ม ${fmtKg(start)} → ตอนนี้ ${fmtKg(now)} → เป้า ${fmtKg(target)} กก.',
            style: const TextStyle(fontSize: 13, color: kMuted)),
        if (lastKg != null) ...[
          const SizedBox(height: 2),
          Text(_lastChangeText(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _lastChangeColor())),
        ],
        const SizedBox(height: 2),
        Text(status, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }

  /// "ครั้งล่าสุด −0.8 กก. เทียบกับ 3 วันก่อน"
  String _lastChangeText() {
    final kg = lastKg!;
    final when = lastDays == null || lastDays == 0 ? 'ครั้งก่อนวันเดียวกัน' : '$lastDays วันก่อน';
    if (kg.abs() < 0.05) return 'ครั้งล่าสุด น้ำหนักเท่าเดิม เทียบกับ$when';
    final towardTarget = target < start ? kg < 0 : kg > 0;
    final warn = towardTarget && _lastChangeTooFast ? ' (เร็วเกินไป)' : '';
    return 'ครั้งล่าสุด ${kg < 0 ? '−' : '+'}${fmtKg(kg.abs())} กก. เทียบกับ$when$warn';
  }

  /// ไปทางเป้า = เขียว, สวนทางเป้า = ส้ม, ไปทางเป้าแต่เร็วเกิน 1 กก./สัปดาห์ = แดง
  Color _lastChangeColor() {
    final kg = lastKg!;
    if (kg.abs() < 0.05) return kMuted;
    final towardTarget = target < start ? kg < 0 : kg > 0;
    if (!towardTarget) return kOrangeText;
    return _lastChangeTooFast ? kRedText : kGreenText;
  }

  /// ลด: ใช้เกณฑ์เดียวกับคำเตือนตอนอัปเดตน้ำหนัก (เกิน 1 กก./สัปดาห์)
  /// เพิ่ม: เกิน 1 กก./สัปดาห์ เหมือนกัน (เพดานเพิ่มน้ำหนักของแอป)
  bool get _lastChangeTooFast {
    final kg = lastKg!;
    final days = lastDays ?? 0;
    return weightLossSpeed(kg < 0 ? kg : -kg, days) != null;
  }
}

/// ถึง/เลยน้ำหนักเป้าหมายแล้ว: ให้เลือก "รักษาน้ำหนัก" (ยกเลิกแผนเดิม) หรือ "ตั้งเป้าใหม่"
/// ระหว่างยังไม่เลือก backend ใช้แคลแบบรักษาน้ำหนักให้อยู่แล้ว
class _TargetReachedCard extends StatefulWidget {
  final AppState app;
  const _TargetReachedCard({required this.app});

  @override
  State<_TargetReachedCard> createState() => _TargetReachedCardState();
}

class _TargetReachedCardState extends State<_TargetReachedCard> {
  bool _busy = false;

  Future<void> _maintain() async {
    setState(() => _busy = true);
    try {
      // เปลี่ยนเป้าหมาย = backend ล้างน้ำหนักเป้าหมายเดิมให้
      await AppState.instance.saveProfile({'goal': 'maintain'});
      if (mounted) showSnack(context, 'เปลี่ยนเป็นรักษาน้ำหนักแล้ว');
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.app.profile ?? {};
    final now = (p['weight'] as num).toDouble();
    final target = (p['target_weight'] as num).toDouble();
    final losing = p['goal'] == 'lose';
    final past = losing ? target - now : now - target;   // เลยเป้าไปกี่กิโล
    final canMaintain = allowedGoalsForBmi(widget.app.bmi).contains('maintain');
    final overshoot = past > 0.5;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: overshoot ? const Color(0xFFFFF7ED) : kGreenBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            overshoot
                ? 'น้ำหนัก${losing ? 'ต่ำ' : 'เกิน'}กว่าเป้าแล้ว ${fmtKg(past)} กก.'
                : 'ถึงเป้าแล้ว 🎉',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: overshoot ? kOrangeText : kGreenText),
          ),
          const SizedBox(height: 4),
          Text(
            overshoot
                ? 'ไม่ต้อง${losing ? 'ลด' : 'เพิ่ม'}ต่อแล้ว ตอนนี้แอปตั้งแคลอรี่ให้พอดีกับที่ร่างกายใช้ เลือกว่าจะทำอะไรต่อ'
                : 'ตอนนี้แอปตั้งแคลอรี่ให้พอดีกับที่ร่างกายใช้ เลือกว่าจะทำอะไรต่อ',
            style: const TextStyle(fontSize: 13, color: kInk, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (canMaintain) ...[
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _maintain,
                    child: const Text('รักษาน้ำหนัก'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const SetupScreen(editing: true)),
                          ),
                  child: const Text('ตั้งเป้าใหม่'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayMeals extends StatelessWidget {
  final List<MealLog> meals;
  final VoidCallback onScan;
  final VoidCallback onOpenMonth;
  const _TodayMeals({required this.meals, required this.onScan, required this.onOpenMonth});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            'วันนี้กินอะไรไปบ้าง',
            trailing: TextButton(
              onPressed: onOpenMonth,
              child: const Text('สรุปทั้งเดือน', style: TextStyle(fontWeight: FontWeight.w700, color: kGreenText)),
            ),
          ),
          if (meals.isEmpty) ...[
            const SizedBox(height: 8),
            const Text('ยังไม่มีมื้อที่บันทึกวันนี้', style: TextStyle(fontSize: 14, color: kMuted)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('สแกนอาหารมื้อแรก'),
              ),
            ),
          ] else
            for (var i = 0; i < meals.length; i++) ...[
              if (i > 0) const Divider(color: Color(0xFFF1F5F9), height: 20),
              _MealRow(meal: meals[i]),
            ],
        ],
      ),
    );
  }
}

class _MealRow extends StatelessWidget {
  final MealLog meal;
  const _MealRow({required this.meal});

  Future<void> _confirmDelete(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ลบมื้อนี้?'),
        content: Text('${meal.foodName} (${mealLabel(meal.mealType)} ${fmtTime(meal.loggedAt)})'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRedText),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await AppState.instance.deleteMeal(meal.logId);
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  /// กดที่แถว: ดูรูปใหญ่และรายละเอียดของมื้อ
  void _showDetail(BuildContext context) {
    final kcal = meal.calories;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (meal.imageUrl != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: _MealImage(url: meal.imageUrl!, fallback: const Icon(Icons.restaurant, size: 48, color: kMuted)),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Text(meal.foodName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
              const SizedBox(height: 4),
              Text('${mealLabel(meal.mealType)} · ${fmtTime(meal.loggedAt)}',
                  style: const TextStyle(fontSize: 14, color: kMuted)),
              const SizedBox(height: 8),
              Text(kcal == null ? 'ไม่มีข้อมูลแคลอรี่' : 'ประมาณ ${fmtInt(kcal)} kcal',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kcal == null ? kMuted : kGreenText)),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: kRedText),
                onPressed: () {
                  Navigator.pop(sheet);
                  _confirmDelete(context);
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('ลบมื้อนี้'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = kMealColors[meal.mealType] ?? kGreen;
    final kcal = meal.calories;
    final timeBox = Center(
      child: Text(fmtTime(meal.loggedAt),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
    );
    // Material โปร่งใส: ให้เห็นเอฟเฟกต์ตอนกด (AppCard เป็น Container สีขาว จะบังเอฟเฟกต์ของ Scaffold)
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showDetail(context),
        child: Row(
          children: [
            // รูปอาหารที่ถ่ายไว้ ถ้าไม่มีรูป (มื้อเก่า) หรือโหลดไม่ได้ แสดงเวลาแทน
            Container(
              width: 52,
              height: 52,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: meal.imageUrl == null ? timeBox : _MealImage(url: meal.imageUrl!, fallback: timeBox),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meal.foodName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kInk)),
                  Text('${mealLabel(meal.mealType)} · ${fmtTime(meal.loggedAt)}',
                      style: const TextStyle(fontSize: 12, color: kMuted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(kcal == null ? 'ไม่มีข้อมูล' : '${fmtInt(kcal)} kcal',
                style: TextStyle(
                    fontSize: kcal == null ? 12 : 15, fontWeight: FontWeight.w700, color: kcal == null ? kMuted : kInk)),
            IconButton(
              tooltip: 'ลบมื้อนี้',
              onPressed: () => _confirmDelete(context),
              icon: const Icon(Icons.delete_outline, color: kMuted, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

/// รูปอาหารจากลิงก์ชั่วคราว ระหว่างโหลดแสดงวงหมุน โหลดไม่ได้ (เช่น ลิงก์หมดอายุ) แสดง fallback
class _MealImage extends StatelessWidget {
  final String url;
  final Widget fallback;
  const _MealImage({required this.url, required this.fallback});

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      errorBuilder: (context, error, stack) => Center(child: fallback),
    );
  }
}

/// ปืนพลุกระดาษ: ยิงขึ้นจากมุมล่างซ้ายและขวาของจอ แล้วร่วงตามแรงโน้มถ่วง พร้อมหมุนและพลิก
class _BurstPiece {
  final bool fromLeft;
  final double angle, speed, size, spin, delay, flip;
  final Color color;
  const _BurstPiece(this.fromLeft, this.angle, this.speed, this.size, this.spin, this.delay, this.flip, this.color);

  static const _colors = [Color(0xFFFFD166), Color(0xFFFF6B6B), Color(0xFF4D96FF), Color(0xFF22C55E), Color(0xFFB794F4)];

  static List<_BurstPiece> random(int n) {
    final r = math.Random();
    return [
      for (var i = 0; i < n; i++)
        _BurstPiece(
          i.isEven,
          (55 + r.nextDouble() * 25) * math.pi / 180, // มุมเงย 55-80 องศา เอียงเข้ากลางจอ
          1.0 + r.nextDouble() * 0.55,
          7 + r.nextDouble() * 6,
          (r.nextDouble() - 0.5) * 16,
          r.nextDouble() * 0.08,
          4 + r.nextDouble() * 6,
          _colors[r.nextInt(_colors.length)],
        ),
    ];
  }
}

class _BurstPainter extends CustomPainter {
  final List<_BurstPiece> pieces;
  final double t; // 0..1 ต่อรอบ
  _BurstPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final h = size.height;
    for (final p in pieces) {
      final s = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0) * 2.4; // วินาทีสมมติ
      if (s <= 0) continue;
      final v = p.speed * h;               // ความเร็วต้น
      final g = 1.1 * h;                   // แรงโน้มถ่วง
      final dx = math.cos(p.angle) * v * s * 0.55;
      final y = h + 10 - math.sin(p.angle) * v * s + 0.5 * g * s * s;
      final x = p.fromLeft ? -10 + dx : size.width + 10 - dx;
      if (y > h + 30) continue;
      paint.color = p.color.withValues(alpha: (1.2 - s / 2.4).clamp(0.0, 1.0));
      // พลิกไปมา (ความกว้างหดขยาย) ให้ดูเหมือนกระดาษจริงที่ปลิว
      final w = p.size * math.cos(s * p.flip).abs().clamp(0.15, 1.0);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(s * p.spin);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: p.size * 0.5),
            const Radius.circular(1.5)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}
