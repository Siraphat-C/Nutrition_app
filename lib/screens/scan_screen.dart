import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../api/api_client.dart';
import '../data/foods.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';
import 'dashboard_screen.dart' show kMealColors;

/// ถ่าย/เลือกรูป → ส่ง /api/analyze → ตรวจเมนู → บันทึก /api/logs
/// ปริมาณใช้ 1 จานมาตรฐาน (kDefaultPlateGrams) ไปก่อน จนกว่าโมเดลประมาณน้ำหนักจะเสร็จ
class ScanScreen extends StatefulWidget {
  final VoidCallback onSaved;
  const ScanScreen({super.key, required this.onSaved});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _picker = ImagePicker();
  Uint8List? _image;
  double _imageAspect = 4 / 3; // กว้าง/สูง ของรูปที่เลือก (กรอบรูปใช้สัดส่วนนี้ จะได้เห็นทั้งจาน)
  String _imageName = 'meal.jpg';
  bool _analyzing = false;
  bool _saving = false;
  String? _error;

  // ผลวิเคราะห์ (แก้ได้)
  double? _confidence;
  bool? _confident;                          // จาก backend: ความมั่นใจถึงเกณฑ์ไหม (เกณฑ์อยู่ที่ backend ที่เดียว)
  int? _scanId;                              // ส่งกลับตอนบันทึก ใช้นับสถิติว่าสแกนแล้วบันทึกจริง
  String _status = 'ok';                     // ok | uncertain | bad_image | not_food (จาก backend)
  String? _notFoodMessage;                   // เหตุผลที่ไม่ใช่รูปอาหาร: no_food | person (ไม่มีผลเมนู)
  List<String> _issueMessages = const [];    // เช่น "รูปเบลอ ถือกล้องให้นิ่งแล้วถ่ายใหม่"
  int? _foodId;
  String? _foodName;
  String? _foodNameTh;
  double? _per100g;
  String _meal = mealForNow();


  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final decoded = await decodeImageFromList(bytes);
      final aspect = decoded.width / decoded.height;
      decoded.dispose();
      setState(() {
        _image = bytes;
        _imageAspect = aspect;
        _imageName = file.name;
        _error = null;
        _notFoodMessage = null;
        _foodId = null;
        _foodName = null;
        _foodNameTh = null;
        _confidence = null;
        _confident = null;
        _scanId = null;
        _status = 'ok';
        _issueMessages = const [];
        _per100g = null;
        _meal = mealForNow();
      });
      await _analyze(bytes, file.name);
    } catch (e) {
      setState(() => _error = source == ImageSource.camera
          ? 'เปิดกล้องไม่ได้ ลองเลือกรูปจากคลังภาพแทน'
          : 'เลือกรูปไม่ได้: $e');
    }
  }

  Future<void> _analyze(Uint8List bytes, String filename) async {
    setState(() => _analyzing = true);
    try {
      final r = await AppState.instance.api.analyze(bytes, filename.isEmpty ? 'food.jpg' : filename);
      setState(() {
        _foodName = r['food_name'] as String?;
        _foodNameTh = r['food_name_th'] as String?;
        _confidence = (r['confidence'] as num?)?.toDouble();
        _confident = r['confident'] as bool?;
        _scanId = (r['scan_id'] as num?)?.toInt();
        _foodId = (r['food_id'] as num?)?.toInt();
        _per100g = (r['calories_per_100g'] as num?)?.toDouble();
        _status = (r['status'] as String?) ?? 'ok';
        _notFoodMessage = _status == 'not_food' ? ((r['reason'] as String?) ?? 'no_food') : null;
        _issueMessages = [for (final m in (r['issue_messages'] as List? ?? const [])) '$m'];
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  double? get _kcal => (_per100g == null || _per100g! <= 0) ? null : _per100g! * kDefaultPlateGrams / 100;

  Future<void> _save() async {
    final id = _foodId;
    if (id == null) return;
    setState(() => _saving = true);
    try {
      final imageSaved = await AppState.instance.addMeal(
          foodId: id, mealType: _meal, grams: kDefaultPlateGrams, manualWeight: false,
          image: _image, imageName: _imageName, scanId: _scanId);
      if (!mounted) return;
      showSnack(context, 'บันทึก${thaiFoodName(_foodName, _foodNameTh)} ใน${kMealThai[_meal]}แล้ว'
          '${imageSaved ? '' : ' (แต่บันทึกรูปไม่สำเร็จ)'}');
      setState(() {
        _image = null;
        _scanId = null;
        _foodId = null;
        _foodName = null;
        _foodNameTh = null;
      });
      widget.onSaved();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const Text('สแกนอาหาร', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kInk)),
        const SizedBox(height: 2),
        const Text('ถ่ายให้เห็นทั้งจาน แสงพอ ไม่เบลอ', style: TextStyle(fontSize: 13, color: kMuted)),
        const SizedBox(height: 16),
        _ImageBox(image: _image, aspect: _imageAspect, analyzing: _analyzing),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _analyzing ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('ถ่ายรูป'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _analyzing ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('เลือกจากคลัง'),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AlertCard(level: AlertLevel.danger, title: 'วิเคราะห์ไม่สำเร็จ', detail: _error!),
        ],
        if (_notFoodMessage != null && !_analyzing) ...[
          const SizedBox(height: 12),
          _NotFoodCard(reason: _notFoodMessage!),
        ],
        if (_foodName != null && !_analyzing) ...[
          if (_issueMessages.isNotEmpty) ...[
            const SizedBox(height: 12),
            AlertCard(
              level: AlertLevel.warning,
              title: 'รูปนี้อาจทำให้ AI ทายผิด',
              detail: '${_issueMessages.join(' · ')}\nกด "ถ่ายรูป" เพื่อถ่ายใหม่ หรือตรวจเมนูด้านล่างก่อนบันทึก',
            ),
          ],
          const SizedBox(height: 14),
          _resultCard(),
          const SizedBox(height: 12),
          _mealCard(),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: (_foodId == null || (_per100g ?? 0) <= 0 || _saving) ? null : _save,
            child: _saving
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(_kcal == null ? 'บันทึกมื้อนี้' : 'บันทึกมื้อนี้ (${fmtInt(_kcal!)} kcal)'),
          ),
          const SizedBox(height: 8),
          const Text('ผลจาก AI อาจคลาดเคลื่อน ตรวจสอบเมนูก่อนบันทึก',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: kMuted)),
        ],
      ],
    );
  }

  Widget _resultCard() {
    final conf = _confidence;
    final low = _confident == false;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(thaiFoodName(_foodName, _foodNameTh),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
              ),
              if (conf != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: low ? kOrangeBg : kGreenBg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text('มั่นใจ ${(conf * 100).toStringAsFixed(0)}%',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: low ? kOrangeText : kGreenText)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(_kcal == null ? 'ยังไม่มีข้อมูลแคลอรี่' : 'ประมาณ ${fmtInt(_kcal!)} kcal',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _kcal == null ? kMuted : kGreenText)),
          if (low) ...[
            const SizedBox(height: 10),
            const Text('AI ไม่ค่อยแน่ใจ ตรวจดูว่าเมนูถูกไหม',
                style: TextStyle(fontSize: 13, color: kOrangeText, fontWeight: FontWeight.w600)),
          ],
          if (_foodId == null) ...[
            const SizedBox(height: 10),
            const Text('เมนูนี้ยังไม่มีในฐานข้อมูล จึงยังบันทึกไม่ได้',
                style: TextStyle(fontSize: 13, color: kRedText, fontWeight: FontWeight.w600)),
          ] else if ((_per100g ?? 0) <= 0) ...[
            const SizedBox(height: 10),
            const Text('เมนูนี้แอดมินยังไม่ได้ใส่แคลอรี่ จึงยังบันทึกไม่ได้',
                style: TextStyle(fontSize: 13, color: kRedText, fontWeight: FontWeight.w600)),
          ],
        ],
      ),
    );
  }

  Widget _mealCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('บันทึกเป็นมื้อ'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in kMealThai.entries)
                ChoiceChip(
                  label: Text(m.value),
                  selected: _meal == m.key,
                  onSelected: (_) => setState(() => _meal = m.key),
                  selectedColor: (kMealColors[m.key] ?? kGreen).withValues(alpha: 0.18),
                  labelStyle: TextStyle(fontWeight: _meal == m.key ? FontWeight.w700 : FontWeight.w500, color: kInk),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImageBox extends StatelessWidget {
  final Uint8List? image;
  final double aspect; // กว้าง/สูง ของรูป
  final bool analyzing;
  const _ImageBox({required this.image, required this.aspect, required this.analyzing});

  // กรอบตามสัดส่วนรูปจริง: เห็นทั้งรูปโดยไม่ตัดขอบ จำกัดไม่ให้สูงหรือแบนเกินไป
  static const _minAspect = 3 / 4; // รูปแนวตั้งของมือถือ
  static const _maxAspect = 16 / 9;

  @override
  Widget build(BuildContext context) {
    // กรอบขาวมีขอบใน: รูปไม่ชิดขอบจอและไม่ติดปุ่มด้านล่าง ดูสมดุลกว่าวางรูปเต็มความกว้าง
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x140F172A), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: image == null ? 4 / 3 : aspect.clamp(_minAspect, _maxAspect),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                // กรอบมีสัดส่วนเท่ารูป จึงเห็นทั้งจานเต็มกรอบ (รูปที่สูงหรือแบนเกินจะมีขอบสีเทาเล็กน้อย)
                ColoredBox(
                  color: kSurface,
                  child: Image.memory(image!, fit: BoxFit.contain),
                )
              else
                Container(
                  color: Colors.white,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.restaurant_rounded, size: 52, color: kGreen),
                      SizedBox(height: 10),
                      Text('ยังไม่มีรูป', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kInk)),
                      SizedBox(height: 2),
                      Text('รองรับ 12 เมนูอาหารจานเดียว', style: TextStyle(fontSize: 12, color: kMuted)),
                    ],
                  ),
                ),
              if (analyzing)
                Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 12),
                      Text('AI กำลังวิเคราะห์…', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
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

/// รูปที่ไม่ใช่อาหาร: แจ้งให้ถ่ายใหม่ (ไม่ใช่เรื่องอันตราย จึงไม่ใช้ AlertCard ที่มีป้าย "อันตราย")
class _NotFoodCard extends StatelessWidget {
  final String reason; // no_food | person
  const _NotFoodCard({required this.reason});

  @override
  Widget build(BuildContext context) {
    final person = reason == 'person';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kOrangeBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kOrangeText.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(person ? Icons.face_retouching_off : Icons.no_food_outlined, color: kOrangeText, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person ? 'รูปนี้เป็นรูปคน' : 'ไม่พบอาหารในรูป',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
                const SizedBox(height: 4),
                const Text('ถ่ายใหม่ให้เห็นจานอาหารชัดๆ แล้ว AI จะบอกเมนูและแคลอรี่ให้',
                    style: TextStyle(fontSize: 13, color: kMuted, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
