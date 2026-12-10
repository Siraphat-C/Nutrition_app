import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../data/foods.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';
import 'exercise_sheet.dart' show activityIcon, kActivityIcons;

/// หน้าแอดมิน (role_id = 1): ภาพรวม / ผู้ใช้ / เมนูอาหาร / กิจกรรม / สถิติการสแกน
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tab = 0;

  Future<void> _logout() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ออกจากระบบ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ออกจากระบบ')),
        ],
      ),
    );
    if (yes == true) await AppState.instance.logout();
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['ภาพรวม', 'จัดการผู้ใช้', 'จัดการเมนูอาหาร', 'จัดการกิจกรรม', 'สถิติการสแกน'];
    return Scaffold(
      appBar: AppBar(
        title: Text('แอดมิน · ${titles[_tab]}'),
        actions: [
          IconButton(tooltip: 'ออกจากระบบ', onPressed: _logout, icon: const Icon(Icons.logout)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: IndexedStack(
              index: _tab,
              children: [
                _Overview(onOpen: (i) => setState(() => _tab = i)),
                const _UsersTab(),
                const _FoodsTab(),
                const _ActivitiesTab(),
                const _ScanStatsTab(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: Colors.white,
        indicatorColor: kGreenBg,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded, color: kGreenDark),
            label: 'ภาพรวม',
          ),
          NavigationDestination(
            icon: Icon(Icons.group_outlined),
            selectedIcon: Icon(Icons.group_rounded, color: kGreenDark),
            label: 'ผู้ใช้',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu_rounded, color: kGreenDark),
            label: 'เมนูอาหาร',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_run_outlined),
            selectedIcon: Icon(Icons.directions_run_rounded, color: kGreenDark),
            label: 'กิจกรรม',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded, color: kGreenDark),
            label: 'สถิติสแกน',
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── ภาพรวม ─────────────────────────

class _Overview extends StatefulWidget {
  final ValueChanged<int> onOpen;
  const _Overview({required this.onOpen});

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  Map<String, dynamic>? _stats;
  int _missingCalories = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = AppState.instance.api;
      final data = await api.adminDashboard();
      final foods = await api.foods();
      if (!mounted) return;
      setState(() {
        _stats = Map<String, dynamic>.from(data['stats'] ?? {});
        _missingCalories = foods.where((f) => (toDouble(f['calories_per_100g']) ?? 0) <= 0).length;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return RefreshIndicator(
      color: kGreenDark,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('สวัสดี, ${AppState.instance.username}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
          const SizedBox(height: 14),
          if (_error != null)
            AlertCard(level: AlertLevel.danger, title: 'โหลดข้อมูลไม่ได้', detail: _error!)
          else if (s == null)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(color: kGreenDark)),
            )
          else ...[
            Row(
              children: [
                Expanded(child: _StatCard(label: 'ผู้ใช้ทั้งหมด', value: '${s['total_users'] ?? 0}', icon: Icons.group_outlined, onTap: () => widget.onOpen(1))),
                const SizedBox(width: 12),
                Expanded(child: _StatCard(label: 'แอดมิน', value: '${s['total_admins'] ?? 0}', icon: Icons.admin_panel_settings_outlined, onTap: () => widget.onOpen(1))),
              ],
            ),
            const SizedBox(height: 12),
            _StatCard(label: 'เมนูอาหาร', value: '${s['total_foods'] ?? 0}', icon: Icons.restaurant_menu_outlined, onTap: () => widget.onOpen(2)),
            if (_missingCalories > 0) ...[
              const SizedBox(height: 12),
              AlertCard(
                level: AlertLevel.warning,
                title: 'มี $_missingCalories เมนูที่ยังไม่มีแคลอรี่',
                detail: 'ผู้ใช้ที่สแกนเมนูเหล่านี้จะเห็น "ยังไม่มีข้อมูล" แตะแท็บเมนูอาหารเพื่อเติมค่า',
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  const _StatCard({required this.label, required this.value, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: kGreenBg, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: kGreenDark),
              ),
              const SizedBox(width: 12),
              Expanded(child: StatTile(label: label, value: value)),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── ผู้ใช้ ─────────────────────────

class _UsersTab extends StatefulWidget {
  const _UsersTab();

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _search = TextEditingController();
  List<Map<String, dynamic>>? _users;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // backend รับคำค้นที่ไม่มีเว้นวรรค
      final q = _search.text.trim().replaceAll(RegExp(r'\s+'), '');
      final users = await AppState.instance.api.adminUsers(q: q);
      if (mounted) {
        setState(() {
          _users = users;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _openForm([Map<String, dynamic>? user]) async {
    final changed = await showDialog<bool>(context: context, builder: (_) => _UserForm(user: user));
    if (changed == true) await _load();
  }

  Future<void> _delete(Map<String, dynamic> user) async {
    final yes = await _confirm(context, 'ลบบัญชี ${user['username']}?',
        'ข้อมูลส่วนตัว มื้ออาหาร และน้ำหนักของผู้ใช้นี้จะถูกลบทั้งหมด ย้อนกลับไม่ได้');
    if (!yes) return;
    try {
      await AppState.instance.api.adminDeleteUser((user['user_id'] as num).toInt());
      if (mounted) showSnack(context, 'ลบบัญชีแล้ว');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = (AppState.instance.user?['user_id'] as num?)?.toInt();
    return Stack(
      children: [
        RefreshIndicator(
          color: kGreenDark,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'ค้นหาชื่อผู้ใช้หรืออีเมล',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(tooltip: 'ค้นหา', onPressed: _load, icon: const Icon(Icons.arrow_forward)),
                ),
              ),
              const SizedBox(height: 14),
              if (_error != null)
                AlertCard(level: AlertLevel.danger, title: 'โหลดรายชื่อไม่ได้', detail: _error!)
              else if (_users == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: kGreenDark)))
              else if (_users!.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Text('ไม่พบผู้ใช้', textAlign: TextAlign.center, style: TextStyle(color: kMuted)),
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < _users!.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        _userTile(_users![i], me),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            backgroundColor: kGreen,
            foregroundColor: Colors.white,
            onPressed: () => _openForm(),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('เพิ่มผู้ใช้'),
          ),
        ),
      ],
    );
  }

  Widget _userTile(Map<String, dynamic> u, int? me) {
    final isAdmin = (u['role_id'] as num?)?.toInt() == 1;
    final isMe = (u['user_id'] as num?)?.toInt() == me;
    return ListTile(
      onTap: () => _openForm(u),
      leading: CircleAvatar(
        backgroundColor: isAdmin ? const Color(0xFFEDE7FE) : kGreenBg,
        child: Icon(isAdmin ? Icons.admin_panel_settings_outlined : Icons.person_outline,
            color: isAdmin ? kPurple : kGreenDark),
      ),
      title: Text('${u['username']}${isMe ? ' (คุณ)' : ''}',
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${u['email']} · ${isAdmin ? 'แอดมิน' : 'ผู้ใช้'}', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: isMe
          ? null
          : IconButton(
              tooltip: 'ลบบัญชี',
              onPressed: () => _delete(u),
              icon: const Icon(Icons.delete_outline, color: kRedText),
            ),
    );
  }
}

class _UserForm extends StatefulWidget {
  final Map<String, dynamic>? user;
  const _UserForm({this.user});

  @override
  State<_UserForm> createState() => _UserFormState();
}

class _UserFormState extends State<_UserForm> {
  final _form = GlobalKey<FormState>();
  late final _username = TextEditingController(text: '${widget.user?['username'] ?? ''}');
  late final _email = TextEditingController(text: '${widget.user?['email'] ?? ''}');
  final _password = TextEditingController();
  late int _role = (widget.user?['role_id'] as num?)?.toInt() ?? 2;
  bool _busy = false;
  String? _error;

  bool get _editing => widget.user != null;
  bool get _isMe =>
      _editing && (widget.user!['user_id'] as num?)?.toInt() == (AppState.instance.user?['user_id'] as num?)?.toInt();

  @override
  void dispose() {
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = AppState.instance.api;
    try {
      if (_editing) {
        final u = widget.user!;
        final fields = <String, dynamic>{
          if (cleanUsername(_username.text) != u['username']) 'username': cleanUsername(_username.text),
          if (_email.text.trim().toLowerCase() != '${u['email']}'.toLowerCase()) 'email': _email.text.trim(),
          if (_role != (u['role_id'] as num?)?.toInt()) 'role_id': _role,
          if (_password.text.isNotEmpty) 'new_password': _password.text,
        };
        if (fields.isEmpty) {
          if (mounted) Navigator.pop(context, false);
          return;
        }
        await api.adminUpdateUser((u['user_id'] as num).toInt(), fields);
      } else {
        await api.adminCreateUser({
          'username': cleanUsername(_username.text),
          'email': _email.text.trim(),
          'password': _password.text,
          'role_id': _role,
        });
      }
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
      title: Text(_editing ? 'แก้ไขผู้ใช้' : 'เพิ่มผู้ใช้'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _username,
                  decoration: const InputDecoration(labelText: 'ชื่อผู้ใช้ (ไทย/อังกฤษ)'),
                  validator: validateUsername,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'อีเมล'),
                  validator: (v) =>
                      RegExp(r'^[\w.+\-]+@[\w\-]+\.[\w.\-]+$').hasMatch(v?.trim() ?? '') ? null : 'กรอกอีเมลให้ถูกต้อง',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: _editing ? 'รหัสผ่านใหม่ (เว้นว่าง = ไม่เปลี่ยน)' : 'รหัสผ่าน (อย่างน้อย 8 ตัว)',
                  ),
                  validator: (v) {
                    final s = v ?? '';
                    if (_editing && s.isEmpty) return null;
                    return s.length < 8 ? 'อย่างน้อย 8 ตัว' : null;
                  },
                ),
                const SizedBox(height: 14),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 2, label: Text('ผู้ใช้'), icon: Icon(Icons.person_outline)),
                    ButtonSegment(value: 1, label: Text('แอดมิน'), icon: Icon(Icons.admin_panel_settings_outlined)),
                  ],
                  selected: {_role},
                  onSelectionChanged: _isMe ? null : (v) => setState(() => _role = v.first),
                ),
                if (_isMe)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('เปลี่ยนสิทธิ์บัญชีตัวเองไม่ได้', style: TextStyle(fontSize: 12, color: kMuted)),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: kRedText, fontSize: 13)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_editing ? 'บันทึก' : 'เพิ่ม')),
      ],
    );
  }
}

// ───────────────────────── เมนูอาหาร ─────────────────────────

class _FoodsTab extends StatefulWidget {
  const _FoodsTab();

  @override
  State<_FoodsTab> createState() => _FoodsTabState();
}

class _FoodsTabState extends State<_FoodsTab> {
  List<Map<String, dynamic>>? _foods;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final foods = await AppState.instance.api.foods();
      // เมนูที่ยังไม่ครบ (ไม่มีชื่อไทยหรือแคลอรี่) ขึ้นก่อน ให้แอดมินเห็นว่าต้องเติม
      foods.sort((a, b) {
        final ia = _incomplete(a) ? 0 : 1, ib = _incomplete(b) ? 0 : 1;
        if (ia != ib) return ia - ib;
        return _name(a).compareTo(_name(b));
      });
      if (mounted) {
        setState(() {
          _foods = foods;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  static String _name(Map<String, dynamic> f) => thaiFoodName(f['food_name'] as String?, f['food_name_th']);
  static bool _hasThai(Map<String, dynamic> f) => '${f['food_name_th'] ?? ''}'.trim().isNotEmpty;
  // 0 kcal = ยังไม่ได้ใส่ค่าจริง (นับแบบเดียวกับหน้าภาพรวมและหน้าสแกน)
  static bool _noKcal(Map<String, dynamic> f) => (toDouble(f['calories_per_100g']) ?? 0) <= 0;
  static bool _incomplete(Map<String, dynamic> f) => !_hasThai(f) || _noKcal(f);

  Future<void> _openForm(Map<String, dynamic> food) async {
    final changed = await showDialog<bool>(context: context, builder: (_) => _FoodForm(food: food));
    if (changed == true) await _load();
  }

  bool _syncing = false;

  /// ดึงชื่อคลาสจากโมเดลมาสร้างเป็นเมนู (หลังเปลี่ยนไฟล์โมเดลโดยไม่รีสตาร์ต backend)
  Future<void> _sync() async {
    setState(() => _syncing = true);
    try {
      final added = await AppState.instance.api.adminSyncFoods();
      if (mounted) showSnack(context, added.isEmpty ? 'เมนูครบตามโมเดลแล้ว' : 'เพิ่มเมนูใหม่ ${added.length} เมนู กดเพื่อเติมชื่อไทยและแคลอรี่');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> f) async {
    final yes = await _confirm(context, 'ลบเมนู ${_name(f)}?',
        'ถ้ามีผู้ใช้บันทึกเมนูนี้ไว้แล้วจะลบไม่ได้ ถ้าโมเดล AI ยังทายเมนูนี้ได้ ผู้ใช้จะเห็นว่าไม่มีในฐานข้อมูล');
    if (!yes) return;
    try {
      await AppState.instance.api.adminDeleteFood((f['food_id'] as num).toInt());
      if (mounted) showSnack(context, 'ลบเมนูแล้ว');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kGreenDark,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text('เมนูมาจากโมเดล AI อัตโนมัติ แตะเมนูเพื่อใส่ชื่อไทยและแคลอรี่ต่อ 100 กรัม',
              style: TextStyle(fontSize: 13, color: kMuted, height: 1.4)),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _syncing ? null : _sync,
              icon: const Icon(Icons.sync, size: 18, color: kGreenText),
              label: const Text('ดึงเมนูใหม่จากโมเดล',
                  style: TextStyle(color: kGreenText, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 4),
          if (_error != null)
            AlertCard(level: AlertLevel.danger, title: 'โหลดเมนูไม่ได้', detail: _error!)
          else if (_foods == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: kGreenDark)))
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < _foods!.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    _foodTile(_foods![i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _foodTile(Map<String, dynamic> f) {
    final kcal = toDouble(f['calories_per_100g']);
    final notInModel = f['in_model'] == false;
    return ListTile(
      onTap: () => _openForm(f),
      title: Text(_hasThai(f) ? _name(f) : 'ยังไม่มีชื่อไทย',
          style: TextStyle(fontWeight: FontWeight.w600, color: _hasThai(f) ? kInk : kOrangeText)),
      subtitle: Text(notInModel ? '${f['food_name']} · โมเดลไม่รู้จักแล้ว' : '${f['food_name']}',
          style: const TextStyle(fontSize: 12, color: kMuted)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          kcal == null || kcal <= 0
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: kOrangeBg, borderRadius: BorderRadius.circular(99)),
                  child: const Text('ยังไม่มีแคลอรี่',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kOrangeText)),
                )
              : Text('${fmtInt(kcal)} kcal', style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          IconButton(
            tooltip: 'ลบเมนู',
            onPressed: () => _delete(f),
            icon: const Icon(Icons.delete_outline, color: kRedText),
          ),
        ],
      ),
    );
  }
}

/// แก้ไขเมนู: ชื่อคลาสมาจากโมเดล แก้ไม่ได้ แอดมินใส่แค่ชื่อไทยกับแคลอรี่
class _FoodForm extends StatefulWidget {
  final Map<String, dynamic> food;
  const _FoodForm({required this.food});

  @override
  State<_FoodForm> createState() => _FoodFormState();
}

class _FoodFormState extends State<_FoodForm> {
  final _form = GlobalKey<FormState>();
  late final _nameTh = TextEditingController(text: '${widget.food['food_name_th'] ?? ''}'.trim());
  late final _kcal = TextEditingController(
      text: toDouble(widget.food['calories_per_100g']) == null ? '' : '${toDouble(widget.food['calories_per_100g'])}');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameTh.dispose();
    _kcal.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final f = widget.food;
    final nameTh = _nameTh.text.trim();
    final kcal = double.parse(_kcal.text.trim());
    final fields = <String, dynamic>{
      if (nameTh != '${f['food_name_th'] ?? ''}'.trim()) 'food_name_th': nameTh,
      if (kcal != toDouble(f['calories_per_100g'])) 'calories_per_100g': kcal,
    };
    try {
      if (fields.isEmpty) {
        if (mounted) Navigator.pop(context, false);
        return;
      }
      await AppState.instance.api.adminUpdateFood((f['food_id'] as num).toInt(), fields);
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
      title: const Text('แก้ไขเมนู'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ชื่อในโมเดล: ${widget.food['food_name']}', style: const TextStyle(fontSize: 13, color: kMuted)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameTh,
                decoration: const InputDecoration(labelText: 'ชื่อเมนูภาษาไทย', hintText: 'เช่น ข้าวมันไก่'),
                validator: (v) {
                  final s = v?.trim() ?? '';
                  if (s.isEmpty || s.length > 100) return 'ยาว 1–100 ตัวอักษร';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _kcal,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'แคลอรี่ต่อ 100 กรัม', suffixText: 'kcal'),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  if (n == null || n < 0 || n > 900) return 'ใส่ตัวเลข 0–900';
                  return null;
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: kRedText, fontSize: 13)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('บันทึก')),
      ],
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String detail) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(detail),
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
  return yes == true;
}

// ───────────────────────── กิจกรรมออกกำลังกาย ─────────────────────────

/// กิจกรรมที่ผู้ใช้เลือกได้ตอนบันทึกการออกกำลังกาย (ตาราง activities)
/// ไม่มีปุ่มลบ: ปิดใช้งานแทน ประวัติเก่ายังแสดงชื่อได้ และเก็บค่า MET ของแต่ละครั้งไว้แล้ว
class _ActivitiesTab extends StatefulWidget {
  const _ActivitiesTab();

  @override
  State<_ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<_ActivitiesTab> {
  List<Map<String, dynamic>>? _items;
  bool _editable = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await AppState.instance.api.adminActivities();
      if (!mounted) return;
      setState(() {
        _items = [for (final a in (data['items'] as List? ?? const [])) Map<String, dynamic>.from(a)];
        _editable = data['editable'] == true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _openForm([Map<String, dynamic>? activity]) async {
    final changed = await showDialog<bool>(context: context, builder: (_) => _ActivityForm(activity: activity));
    if (changed == true) await _load();
  }

  Future<void> _setActive(Map<String, dynamic> a, bool active) async {
    try {
      await AppState.instance.api.adminUpdateActivity('${a['key']}', {'is_active': active});
      if (mounted) showSnack(context, active ? 'เปิดใช้ ${a['name_th']} แล้ว' : 'ปิด ${a['name_th']} แล้ว ผู้ใช้จะเลือกไม่ได้');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final activeCount = items?.where((a) => a['is_active'] == true).length ?? 0;
    return RefreshIndicator(
      color: kGreenDark,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text('กิจกรรมที่ผู้ใช้เลือกได้ตอนบันทึกการออกกำลังกาย แคลอรี่ = (MET − 1) × น้ำหนัก × ชั่วโมง '
              'ค่า MET ควรมาจาก 2024 Adult Compendium of Physical Activities',
              style: TextStyle(fontSize: 13, color: kMuted, height: 1.4)),
          const SizedBox(height: 6),
          if (_editable)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add, size: 18, color: kGreenText),
                label: const Text('เพิ่มกิจกรรม', style: TextStyle(color: kGreenText, fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 4),
          if (_error != null)
            AlertCard(level: AlertLevel.danger, title: 'โหลดกิจกรรมไม่ได้', detail: _error!)
          else if (items == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: kGreenDark)))
          else ...[
            if (!_editable) ...[
              const AlertCard(
                level: AlertLevel.info,
                title: 'ยังแก้ไขกิจกรรมไม่ได้',
                detail: 'ตอนนี้แสดง 20 กิจกรรมตั้งต้น ให้รัน supabase/migrations/012_activities.sql ก่อน',
              ),
              const SizedBox(height: 12),
            ],
            Text('เปิดใช้ $activeCount จาก ${items.length} กิจกรรม',
                style: const TextStyle(fontSize: 13, color: kMuted)),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    _tile(items[i]),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> a) {
    final active = a['is_active'] == true;
    final code = a['compendium_code'];
    return ListTile(
      onTap: _editable ? () => _openForm(a) : null,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: active ? kOrangeBg : kSurface, borderRadius: BorderRadius.circular(12)),
        child: Icon(activityIcon('${a['key']}', a['icon'] as String?), color: active ? kOrangeText : kMuted),
      ),
      title: Text('${a['name_th']}',
          style: TextStyle(fontWeight: FontWeight.w600, color: active ? kInk : kMuted)),
      subtitle: Text('MET ${a['met']}${code == null ? ' · ไม่มีรหัส Compendium' : ' · Compendium $code'}'
          '${active ? '' : ' · ปิดใช้งาน'}',
          style: const TextStyle(fontSize: 12, color: kMuted)),
      trailing: Switch(
        value: active,
        activeTrackColor: kGreen,
        onChanged: _editable ? (v) => _setActive(a, v) : null,
      ),
    );
  }
}

class _ActivityForm extends StatefulWidget {
  final Map<String, dynamic>? activity; // null = เพิ่มใหม่
  const _ActivityForm({this.activity});

  @override
  State<_ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<_ActivityForm> {
  static final _codePattern = RegExp(r'^[0-9]{5}$');

  final _form = GlobalKey<FormState>();
  late final bool _isNew = widget.activity == null;
  late final _nameTh = TextEditingController(text: '${widget.activity?['name_th'] ?? ''}');
  late final _met = TextEditingController(text: widget.activity == null ? '' : '${widget.activity!['met']}');
  late final _code = TextEditingController(text: '${widget.activity?['compendium_code'] ?? ''}');
  late String _icon = (widget.activity?['icon'] as String?) ?? 'fitness';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameTh.dispose();
    _met.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final code = _code.text.trim();
    final fields = <String, dynamic>{
      'name_th': _nameTh.text.trim(),
      'met': double.parse(_met.text.trim()),
      'compendium_code': code.isEmpty ? null : code,
      'icon': _icon,
    };
    try {
      final api = AppState.instance.api;
      if (_isNew) {
        await api.adminCreateActivity(fields); // รหัสกิจกรรม backend ตั้งให้เอง
      } else {
        await api.adminUpdateActivity('${widget.activity!['key']}', fields);
      }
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
      title: Text(_isNew ? 'เพิ่มกิจกรรม' : 'แก้ไขกิจกรรม'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _nameTh,
                  decoration: const InputDecoration(labelText: 'ชื่อภาษาไทย', hintText: 'เช่น ซุมบ้า'),
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty || s.length > 100) return 'ยาว 1–100 ตัวอักษร';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _met,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'ค่า MET', helperText: 'มากกว่า 1 ถึง 25 (ทศนิยม 1 ตำแหน่ง)'),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 1 || n > 25) return 'ใส่ตัวเลขมากกว่า 1 ถึง 25';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'รหัส Compendium (ไม่บังคับ)', hintText: 'เช่น 03025', helperText: 'ใช้ตรวจย้อนกลับว่าค่า MET มาจากไหน'),
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isNotEmpty && !_codePattern.hasMatch(s)) return 'ตัวเลข 5 หลัก';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                const Text('ไอคอน', style: TextStyle(fontSize: 13, color: kMuted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in kActivityIcons.entries)
                      ChoiceChip(
                        label: Icon(e.value, size: 20, color: _icon == e.key ? kGreenText : kMuted),
                        selected: _icon == e.key,
                        selectedColor: kGreenBg,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _icon = e.key),
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: kRedText, fontSize: 13)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('บันทึก')),
      ],
    );
  }
}


// ───────────────────────── สถิติการสแกน ─────────────────────────

/// ทุกครั้งที่ผู้ใช้สแกน backend จดผลไว้ (ตาราง scan_events ไม่เก็บรูป)
/// หน้านี้สรุปว่าแต่ละผลเกิดบ่อยแค่ไหน และเมนูไหนที่ AI ไม่แน่ใจหรือสับสนกับเมนูอื่น
class _ScanStatsTab extends StatefulWidget {
  const _ScanStatsTab();

  @override
  State<_ScanStatsTab> createState() => _ScanStatsTabState();
}

class _ScanStatsTabState extends State<_ScanStatsTab> {
  static const _periods = [7, 30, 90];
  int _days = 30;
  Map<String, dynamic>? _data;
  String? _error;
  bool _notReady = false; // 409 = ยังไม่ได้รัน migration 011

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await AppState.instance.api.adminScanStats(days: _days);
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
          _notReady = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _notReady = e.status == 409;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _setDays(int days) {
    if (days == _days) return;
    setState(() {
      _days = days;
      _data = null;
    });
    _load();
  }

  static int _int(dynamic v) => (v as num?)?.toInt() ?? 0;
  static String _pct(int part, int whole) => whole == 0 ? '-' : '${(part * 100 / whole).round()}%';
  static String _menuName(String? name, dynamic th) => thaiFoodName(name, th);

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return RefreshIndicator(
      color: kGreenDark,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text('ผลการสแกนของผู้ใช้ทุกคน (ไม่เก็บรูป เก็บแค่ผลที่ AI ตอบ) '
              'ใช้ดูว่าเจอรูปที่ไม่ใช่อาหารบ่อยไหม และเมนูไหนที่ AI ยังไม่แน่ใจ',
              style: TextStyle(fontSize: 13, color: kMuted, height: 1.4)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final p in _periods)
                ChoiceChip(
                  label: Text('$p วัน'),
                  selected: _days == p,
                  selectedColor: kGreenBg,
                  labelStyle: TextStyle(
                      fontWeight: FontWeight.w700, color: _days == p ? kGreenText : kMuted),
                  onSelected: (_) => _setDays(p),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_error != null)
            AlertCard(
              level: _notReady ? AlertLevel.info : AlertLevel.danger,
              title: _notReady ? 'ยังไม่ได้เปิดใช้สถิติการสแกน' : 'โหลดสถิติไม่ได้',
              detail: _error!,
            )
          else if (d == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: kGreenDark)))
          else if (_int(d['total']) == 0)
            AlertCard(level: AlertLevel.info, title: 'ยังไม่มีการสแกนใน $_days วันนี้', detail: 'เมื่อผู้ใช้สแกนรูป ผลจะขึ้นที่นี่')
          else
            ..._content(d),
        ],
      ),
    );
  }

  List<Widget> _content(Map<String, dynamic> d) {
    final total = _int(d['total']);
    final byStatus = Map<String, dynamic>.from(d['by_status'] ?? {});
    final reasons = Map<String, dynamic>.from(d['not_food_by_reason'] ?? {});
    final saveRate = (d['save_rate'] as num?)?.toDouble();
    final menus = [for (final m in (d['menus'] as List? ?? const [])) Map<String, dynamic>.from(m)];
    final pairs = [for (final p in (d['confused_pairs'] as List? ?? const [])) Map<String, dynamic>.from(p)];
    return [
      Row(
        children: [
          Expanded(child: AppCard(child: StatTile(label: 'สแกนทั้งหมด', value: fmtInt(total)))),
          const SizedBox(width: 12),
          Expanded(
            child: AppCard(
              child: StatTile(
                label: 'สแกนแล้วกดบันทึก',
                value: saveRate == null ? '-' : '${(saveRate * 100).round()}%',
                sub: '${fmtInt(_int(d['saved']))} ครั้ง',
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader('ผลการสแกน'),
            const SizedBox(height: 10),
            _statusRow('ทายเมนูได้', _int(byStatus['ok']), total, kGreen),
            _statusRow('AI ไม่ค่อยแน่ใจ', _int(byStatus['uncertain']), total, kOrange),
            _statusRow('รูปไม่ชัด (เบลอ มืด สว่างจ้า)', _int(byStatus['bad_image']), total, kPurple),
            _statusRow('ไม่ใช่รูปอาหาร', _int(byStatus['not_food']), total, kRed),
            if (_int(byStatus['not_food']) > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'ไม่เจออาหาร ${fmtInt(_int(reasons['no_food']))} ครั้ง · เป็นรูปคน ${fmtInt(_int(reasons['person']))} ครั้ง',
                  style: const TextStyle(fontSize: 12, color: kMuted),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader('เมนูที่ AI ทาย'),
            const SizedBox(height: 4),
            const Text('เรียงตามจำนวนครั้ง · "ไม่แน่ใจ" รวมรูปไม่ชัดด้วย',
                style: TextStyle(fontSize: 12, color: kMuted)),
            const SizedBox(height: 8),
            for (var i = 0; i < menus.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFFF1F5F9)),
              _menuRow(menus[i]),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader('คู่เมนูที่ AI สับสน'),
            const SizedBox(height: 4),
            const Text('ตอนที่ AI ไม่แน่ใจ เมนูอันดับ 1 กับอันดับ 2 เป็นคู่ไหนบ่อยที่สุด (ควรเก็บรูปเพิ่มให้คู่นี้)',
                style: TextStyle(fontSize: 12, color: kMuted, height: 1.4)),
            const SizedBox(height: 8),
            if (pairs.isEmpty)
              const Text('ยังไม่มี', style: TextStyle(color: kMuted))
            else
              for (final p in pairs)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_menuName(p['a'] as String?, p['a_th'])}  ↔  ${_menuName(p['b'] as String?, p['b_th'])}',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: kInk),
                        ),
                      ),
                      Text('${fmtInt(_int(p['count']))} ครั้ง',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: kOrangeText)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ];
  }

  Widget _statusRow(String label, int count, int total, Color color) {
    final frac = total == 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(color: kInk))),
              Text('${fmtInt(count)} ครั้ง · ${_pct(count, total)}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: frac,
              minHeight: 8,
              color: color,
              backgroundColor: kSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuRow(Map<String, dynamic> m) {
    final scans = _int(m['scans']);
    final unsure = _int(m['uncertain']);
    final conf = (m['avg_confidence'] as num?)?.toDouble() ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_menuName(m['food_name'] as String?, m['food_name_th']),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: kInk)),
                Text('ความมั่นใจเฉลี่ย ${(conf * 100).round()}% · บันทึก ${fmtInt(_int(m['saved']))} ครั้ง',
                    style: const TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${fmtInt(scans)} ครั้ง', style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
              if (unsure > 0)
                Text('ไม่แน่ใจ ${fmtInt(unsure)} (${_pct(unsure, scans)})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kOrangeText)),
            ],
          ),
        ],
      ),
    );
  }
}
