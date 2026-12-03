import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 1234.5 -> "1,235"
String fmtInt(num value) {
  final s = value.round().abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return value < 0 ? '-$buf' : buf.toString();
}

String fmtTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _thaiMonths = [
  'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
  'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม',
];
const _thaiDays = ['จันทร์', 'อังคาร', 'พุธ', 'พฤหัสบดี', 'ศุกร์', 'เสาร์', 'อาทิตย์'];

/// วันพฤหัสบดี 19 พฤศจิกายน 2569
String fmtThaiDate(DateTime d) =>
    'วัน${_thaiDays[d.weekday - 1]} ${d.day} ${_thaiMonths[d.month - 1]} ${d.year + 543}';

String fmtThaiShortDate(DateTime d) => '${d.day} ${_thaiMonths[d.month - 1]} ${d.year + 543}';

/// น้ำหนักแบบตัด .0 ทิ้ง: 82.0 -> "82", 82.5 -> "82.5"
String fmtKg(double kg) => kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toStringAsFixed(1);

/// "55 กก. ภายใน 12 ก.พ. 2570" จาก target_weight / target_days_left ของโปรไฟล์ (ไม่ได้ตั้ง = null)
String? targetText(Map<String, dynamic> profile) {
  if (profile['target_active'] != true) return null;
  final kg = (profile['target_weight'] as num?)?.toDouble();
  final days = (profile['target_days_left'] as num?)?.toInt();
  if (kg == null || days == null) return null;
  final end = DateTime.now().add(Duration(days: days));
  return '${fmtKg(kg)} กก. ภายใน ${fmtThaiShortDate(end)}';
}

/// เกณฑ์ BMI คนเอเชีย/คนไทย
({String label, Color color}) bmiCategory(double bmi) {
  if (bmi < 18.5) return (label: 'น้ำหนักน้อยเกินไป', color: kBlue);
  if (bmi < 23) return (label: 'น้ำหนักปกติ', color: kGreenText);
  if (bmi < 25) return (label: 'น้ำหนักเกินเล็กน้อย', color: kOrangeText);
  if (bmi < 30) return (label: 'อ้วน', color: kRedText);
  return (label: 'อ้วนมาก', color: kRedText);
}

/// เป้าหมายที่เลือกได้ตาม BMI (ตรงกับ nutrition.allowed_goals ใน backend)
/// ผอม (< 18.5) ลดน้ำหนักไม่ได้, น้ำหนักเกินเกณฑ์เอเชีย (>= 23) เลือกได้แค่ลดน้ำหนัก
List<String> allowedGoalsForBmi(double? bmi) {
  if (bmi == null) return const ['lose', 'maintain', 'gain'];
  if (bmi < 18.5) return const ['maintain', 'gain'];
  if (bmi >= 23) return const ['lose'];
  return const ['lose', 'maintain', 'gain'];
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? kRedText : kInk,
      behavior: SnackBarBehavior.floating,
    ));
}

/// ชื่อผู้ใช้: ไทย อังกฤษ ตัวเลข _ . เว้นวรรคได้ทีละ 1 ช่องระหว่างคำ (ตรงกับ backend)
final usernamePattern = RegExp(r'^[A-Za-z0-9_.฀-๿]+( [A-Za-z0-9_.฀-๿]+)*$');

/// ตัดเว้นวรรคหัวท้าย และรวมเว้นวรรคซ้อนเป็นช่องเดียว
String cleanUsername(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

String? validateUsername(String? v) {
  final s = cleanUsername(v ?? '');
  if (s.length < 3 || s.length > 50) return 'ต้องยาว 3–50 ตัวอักษร';
  if (!usernamePattern.hasMatch(s)) return 'ใช้ได้เฉพาะตัวอักษรไทย/อังกฤษ ตัวเลข _ . และเว้นวรรค';
  return null;
}

/// ระดับความเร็วการลดน้ำหนัก (ใช้เกณฑ์เดียวกับ backend dashboard.py)
/// - ไม่เกิน 1 กก./สัปดาห์ = ปลอดภัย (CDC, NHS, NICE)
/// - เกิน 1 กก./สัปดาห์ = เร็วกว่าที่แนะนำ
/// - เกิน 1.4 กก./สัปดาห์ = อันตราย (NIDDK: เสี่ยงนิ่วในถุงน้ำดี)
/// ถ้าห่างกันไม่ถึง 7 วัน ให้คิดเหมือนเป็น 1 สัปดาห์ (น้ำหนักแกว่งรายวันจะได้ไม่เตือนผิด)
const kSafeLossKgPerWeek = 1.0;
const kDangerLossKgPerWeek = 1.4;

/// ผลการตรวจ: null = ไม่ได้ลด/ปลอดภัย, ไม่งั้นคืน (อันตรายไหม, กก./สัปดาห์)
(bool danger, double perWeek)? weightLossSpeed(double changeKg, int days) {
  if (changeKg >= 0) return null;
  final perWeek = -changeKg / (days < 7 ? 7 : days) * 7;
  if (perWeek <= kSafeLossKgPerWeek) return null;
  return (perWeek > kDangerLossKgPerWeek, perWeek);
}

/// ตัวอักษรแรกของชื่อสำหรับรูปโปรไฟล์ ข้ามสระหน้า (เ แ โ ใ ไ) ให้ได้พยัญชนะ เช่น "โป๊ง" ได้ "ป"
String nameInitial(String name) {
  final t = name.trim();
  for (final r in t.runes) {
    if (r >= 0x0E40 && r <= 0x0E44) continue;
    return String.fromCharCode(r).toUpperCase();
  }
  return t.isEmpty ? '?' : String.fromCharCode(t.runes.first).toUpperCase();
}
