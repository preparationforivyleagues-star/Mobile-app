import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Design tokens — exact match to home_screen.dart
// ─────────────────────────────────────────────────────────────────────────────
const _bg        = Colors.black;
const _surface   = Color(0xFF111111);
const _surfaceHi = Color(0xFF1A1A1A);
const _border    = Color(0xFF1C1C1C);
const _borderHi  = Color(0xFF2A2A2A);
const _accent    = Color(0xFF23A6E2);
const _accentDim = Color(0xFF0A1A28);
const _green     = Color(0xFF34C47C);
const _red       = Color(0xFFEF4444);
const _amber     = Color(0xFFE08A23);
const _purple    = Color(0xFF8B5CF6);
const _txt       = Colors.white;
const _txtMuted  = Color(0xFF6B7280);
const _txtDim    = Color(0xFF4A5568);

// ─────────────────────────────────────────────────────────────────────────────
// Models
// ─────────────────────────────────────────────────────────────────────────────

enum TaskPriority { high, medium, low }
enum TaskCategory { work, personal, health, finance, learning, other }
enum TaskStatus { pending, running, completed, failed }

class ScheduledTask {
  final String id;
  final String title;
  final String description;
  final DateTime scheduledTime;
  final TaskCategory category;
  final TaskPriority priority;
  final int estimatedDuration; // minutes
  final List<String> aiSuggestions;
  final int reminderMinutes;
  final String emoji;
  TaskStatus status;

  ScheduledTask({
    required this.id,
    required this.title,
    required this.description,
    required this.scheduledTime,
    required this.category,
    required this.priority,
    required this.estimatedDuration,
    required this.aiSuggestions,
    required this.reminderMinutes,
    required this.emoji,
    this.status = TaskStatus.pending,
  });

  factory ScheduledTask.fromJson(Map<String, dynamic> j) {
    TaskPriority parsePriority(String? s) {
      switch (s?.toLowerCase()) {
        case 'high': return TaskPriority.high;
        case 'low': return TaskPriority.low;
        default: return TaskPriority.medium;
      }
    }
    TaskCategory parseCategory(String? s) {
      switch (s?.toLowerCase()) {
        case 'work': return TaskCategory.work;
        case 'personal': return TaskCategory.personal;
        case 'health': return TaskCategory.health;
        case 'finance': return TaskCategory.finance;
        case 'learning': return TaskCategory.learning;
        default: return TaskCategory.other;
      }
    }
    DateTime parseTime(dynamic raw) {
      try {
        if (raw is String && raw.isNotEmpty) return DateTime.parse(raw).toLocal();
      } catch (_) {}
      return DateTime.now().add(const Duration(days: 1));
    }

    return ScheduledTask(
      id: j['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: j['title'] as String? ?? 'Untitled Task',
      description: j['description'] as String? ?? '',
      scheduledTime: parseTime(j['scheduledTime']),
      category: parseCategory(j['category'] as String?),
      priority: parsePriority(j['priority'] as String?),
      estimatedDuration: (j['estimatedDuration'] as num?)?.toInt() ?? 30,
      aiSuggestions: (j['aiSuggestions'] as List?)?.cast<String>() ?? [],
      reminderMinutes: (j['reminderMinutes'] as num?)?.toInt() ?? 15,
      emoji: j['emoji'] as String? ?? '📋',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'scheduledTime': scheduledTime.toIso8601String(),
    'category': category.name,
    'priority': priority.name,
    'estimatedDuration': estimatedDuration,
    'aiSuggestions': aiSuggestions,
    'reminderMinutes': reminderMinutes,
    'emoji': emoji,
    'status': status.name,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// API Service
// ─────────────────────────────────────────────────────────────────────────────

class SchedulerApiService {
  static const String _baseUrl =
      'https://ai-keyboard-backend.vishwajeetadkine705.workers.dev';

  String? get _token =>
      Supabase.instance.client.auth.currentSession?.accessToken;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  Future<ScheduledTask?> parseTask(String input) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/scheduler/parse'),
        headers: _headers,
        body: jsonEncode({'input': input}),
      );
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      final taskJson = data['task'] as Map<String, dynamic>?;
      if (taskJson == null) return null;
      taskJson['id'] = DateTime.now().millisecondsSinceEpoch.toString();
      return ScheduledTask.fromJson(taskJson);
    } catch (_) {
      return null;
    }
  }

  Future<List<ScheduledTask>> getSuggestions(List<ScheduledTask> existing) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/scheduler/suggest'),
        headers: _headers,
        body: jsonEncode({
          'context': 'Give me smart task suggestions for today',
          'existingTasks': existing.map((t) => t.toJson()).toList(),
        }),
      );
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body);
      final list = data['suggestions'] as List? ?? [];
      return list.map((j) {
        final m = Map<String, dynamic>.from(j as Map);
        m['id'] = DateTime.now().millisecondsSinceEpoch.toString() +
            list.indexOf(j).toString();
        return ScheduledTask.fromJson(m);
      }).toList();
    } catch (_) {
      return [];
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Smart Scheduler Screen
// ─────────────────────────────────────────────────────────────────────────────

class SmartSchedulerScreen extends StatefulWidget {
  const SmartSchedulerScreen({super.key});

  @override
  State<SmartSchedulerScreen> createState() => _SmartSchedulerScreenState();
}

class _SmartSchedulerScreenState extends State<SmartSchedulerScreen>
    with TickerProviderStateMixin {
  final _api = SchedulerApiService();
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  final List<ScheduledTask> _tasks = [];
  List<ScheduledTask> _suggestions = [];

  bool _parsing = false;
  bool _loadingSuggestions = false;
  int _selectedTab = 0; // 0 = Upcoming, 1 = Suggestions

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
    _loadSuggestions();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    setState(() => _loadingSuggestions = true);
    final s = await _api.getSuggestions(_tasks);
    if (mounted) setState(() { _suggestions = s; _loadingSuggestions = false; });
  }

  Future<void> _parseAndAddTask() async {
    final input = _inputCtrl.text.trim();
    if (input.isEmpty) return;
    setState(() => _parsing = true);
    HapticFeedback.lightImpact();

    final task = await _api.parseTask(input);
    if (mounted) {
      setState(() { _parsing = false; });
      if (task != null) {
        _inputCtrl.clear();
        _showTaskPreview(task);
      } else {
        _snack('Could not parse task. Try being more specific.', err: true);
      }
    }
  }

  void _showTaskPreview(ScheduledTask task) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskPreviewSheet(
        task: task,
        onConfirm: (t) {
          setState(() => _tasks.add(t));
          _snack('Task scheduled ✓');
        },
      ),
    );
  }

  void _addSuggestion(ScheduledTask task) {
    final copy = ScheduledTask(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: task.title,
      description: task.description,
      scheduledTime: task.scheduledTime,
      category: task.category,
      priority: task.priority,
      estimatedDuration: task.estimatedDuration,
      aiSuggestions: task.aiSuggestions,
      reminderMinutes: task.reminderMinutes,
      emoji: task.emoji,
    );
    setState(() {
      _tasks.add(copy);
      _suggestions.remove(task);
    });
    HapticFeedback.lightImpact();
    _snack('Added to schedule ✓');
  }

  void _deleteTask(ScheduledTask task) {
    setState(() => _tasks.remove(task));
    HapticFeedback.mediumImpact();
  }

  void _markComplete(ScheduledTask task) {
    setState(() => task.status = TaskStatus.completed);
    HapticFeedback.lightImpact();
  }

  void _snack(String msg, {bool err = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: const TextStyle(color: _txt, fontSize: 13)),
      backgroundColor: err ? const Color(0xFF1A0808) : _accentDim,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      duration: const Duration(seconds: 2),
    ));
  }

  // ── Sorting ─────────────────────────────────────────────────────────────────
  List<ScheduledTask> get _sortedTasks {
    final pending =
        _tasks.where((t) => t.status != TaskStatus.completed).toList()
          ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    final done =
        _tasks.where((t) => t.status == TaskStatus.completed).toList();
    return [...pending, ...done];
  }

  // ── Build ───────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Column(
            children: [
              _topBar(),
              _commandInput(),
              _tabSwitcher(),
              Expanded(
                child: _selectedTab == 0 ? _upcomingList() : _suggestionsList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top Bar ─────────────────────────────────────────────────────────────────
  Widget _topBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: const BoxDecoration(
        color: _bg,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: _txtMuted, size: 14),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Smart Schedule',
                  style: TextStyle(
                      color: _txt, fontSize: 16,
                      fontWeight: FontWeight.w800, letterSpacing: -0.2)),
              Text('AI-powered task automation',
                  style: TextStyle(
                      color: _txtDim, fontSize: 11,
                      letterSpacing: 0.3, fontWeight: FontWeight.w500)),
            ]),
          ),
          // AI efficiency badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _accent.withOpacity(0.2)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 6, height: 6,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: _accent)),
              const SizedBox(width: 5),
              Text('${_tasks.where((t) => t.status == TaskStatus.completed).length}/${_tasks.length} done',
                  style: const TextStyle(
                      color: _accent, fontSize: 9,
                      fontWeight: FontWeight.w800, letterSpacing: 0.8)),
            ]),
          ),
        ],
      ),
    );
  }

  // ── Command Input ───────────────────────────────────────────────────────────
  Widget _commandInput() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderHi),
      ),
      child: Row(
        children: [
          // Lightning icon
          Container(
            width: 40, height: 40,
            margin: const EdgeInsets.only(left: 4),
            decoration: BoxDecoration(
              color: _accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.bolt_rounded, color: _accent, size: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _inputCtrl,
              style: const TextStyle(color: _txt, fontSize: 14, height: 1.4),
              decoration: const InputDecoration(
                hintText: 'Directly Ask Stremini...',
                hintStyle: TextStyle(color: _txtDim, fontSize: 13),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
              maxLines: 1,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _parseAndAddTask(),
            ),
          ),
          const SizedBox(width: 8),
          // Send button
          GestureDetector(
            onTap: _parsing ? null : _parseAndAddTask,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: _parsing ? _txtDim : _accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: _parsing
                  ? const SizedBox(
                      width: 14, height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(_txt)))
                  : const Text('COMMAND',
                      style: TextStyle(
                          color: _txt, fontSize: 11,
                          fontWeight: FontWeight.w800, letterSpacing: 0.8)),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  // ── Quick action chips ──────────────────────────────────────────────────────
  Widget _quickChips() {
    final chips = [
      ('📞 Schedule Call', 'Schedule a call for tomorrow morning'),
      ('📅 Set Meeting', 'Set up a team meeting this week'),
      ('⚙️ Automate Task', 'Create an automation task for tonight'),
    ];
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: chips.map((chip) {
          return GestureDetector(
            onTap: () {
              _inputCtrl.text = chip.$2;
              _parseAndAddTask();
            },
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _border),
              ),
              child: Text(chip.$1,
                  style: const TextStyle(
                      color: _txtMuted, fontSize: 12,
                      fontWeight: FontWeight.w500)),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Tab Switcher ────────────────────────────────────────────────────────────
  Widget _tabSwitcher() {
    return Column(
      children: [
        const SizedBox(height: 12),
        _quickChips(),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _tabBtn('Upcoming Flow', 0),
              const SizedBox(width: 8),
              _tabBtn('Suggestions', 1),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Divider(color: _border, height: 1),
      ],
    );
  }

  Widget _tabBtn(String label, int index) {
    final active = _selectedTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _accentDim : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: active ? _accent.withOpacity(0.3) : Colors.transparent),
        ),
        child: Text(label,
            style: TextStyle(
                color: active ? _accent : _txtMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ── Upcoming List ───────────────────────────────────────────────────────────
  Widget _upcomingList() {
    if (_sortedTasks.isEmpty) {
      return _emptyState(
        icon: Icons.calendar_today_outlined,
        title: 'No tasks scheduled',
        subtitle: 'Type a task above or add from suggestions',
      );
    }

    // Group by date
    final grouped = <String, List<ScheduledTask>>{};
    for (final task in _sortedTasks) {
      final key = _dateKey(task.scheduledTime);
      grouped.putIfAbsent(key, () => []).add(task);
    }

    return ListView(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
      children: grouped.entries.map((entry) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              child: Text(entry.key,
                  style: const TextStyle(
                      color: _txtDim, fontSize: 11,
                      fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            ),
            ...entry.value.map((task) => _taskCard(task)),
            const SizedBox(height: 8),
          ],
        );
      }).toList(),
    );
  }

  String _dateKey(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskDay = DateTime(dt.year, dt.month, dt.day);
    final diff = taskDay.difference(today).inDays;
    if (diff == 0) return 'TODAY';
    if (diff == 1) return 'TOMORROW';
    if (diff > 1 && diff < 7) {
      return dt.toLocaleDateString('en-US', weekday: 'long').toUpperCase();
    }
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  // ── Task Card ───────────────────────────────────────────────────────────────
  Widget _taskCard(ScheduledTask task) {
    final isDone = task.status == TaskStatus.completed;
    final priorityColor = _priorityColor(task.priority);

    return Dismissible(
      key: Key(task.id),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: _green.withOpacity(0.15),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _green.withOpacity(0.3)),
        ),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.check_rounded, color: _green),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: _red.withOpacity(0.15),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _red.withOpacity(0.3)),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline_rounded, color: _red),
      ),
      onDismissed: (dir) {
        if (dir == DismissDirection.startToEnd) {
          _markComplete(task);
        } else {
          _deleteTask(task);
        }
      },
      child: GestureDetector(
        onTap: () => _showTaskDetail(task),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDone ? _surface.withOpacity(0.5) : _surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: isDone ? _border : priorityColor.withOpacity(0.15)),
          ),
          child: Row(
            children: [
              // Left accent bar
              Container(
                width: 3,
                height: 50,
                decoration: BoxDecoration(
                  color: isDone ? _txtDim : priorityColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 14),
              // Emoji icon
              Container(
                width: 42, height: 42,
                decoration: BoxDecoration(
                  color: isDone
                      ? _surfaceHi
                      : _categoryColor(task.category).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(task.emoji,
                      style: TextStyle(
                          fontSize: 20,
                          color: isDone ? Colors.transparent : null)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task.title,
                        style: TextStyle(
                            color: isDone ? _txtDim : _txt,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            decoration: isDone
                                ? TextDecoration.lineThrough
                                : TextDecoration.none),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Row(children: [
                      Text(_formatTime(task.scheduledTime),
                          style: const TextStyle(
                              color: _txtMuted, fontSize: 11,
                              fontWeight: FontWeight.w500)),
                      const Text(' · ',
                          style: TextStyle(color: _txtDim, fontSize: 11)),
                      Text('${task.estimatedDuration}m',
                          style: const TextStyle(
                              color: _txtMuted, fontSize: 11)),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!isDone)
                    _inTag(_timeUntilTag(task.scheduledTime)),
                  const SizedBox(height: 6),
                  const Icon(Icons.chevron_right_rounded,
                      color: _txtDim, size: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inTag(String label) {
    final urgent = label.startsWith('IN') &&
        (label.contains('M') || (label.contains('H') && !label.contains('H ')));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: urgent ? _amber.withOpacity(0.12) : _txtDim.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: TextStyle(
              color: urgent ? _amber : _txtMuted,
              fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }

  String _timeUntilTag(DateTime dt) {
    final diff = dt.difference(DateTime.now());
    if (diff.isNegative) return 'OVERDUE';
    if (diff.inMinutes < 60) return 'IN ${diff.inMinutes}M';
    if (diff.inHours < 24) return 'IN ${diff.inHours}H ${diff.inMinutes % 60}M';
    return 'IN ${diff.inDays}D';
  }

  // ── Suggestions List ────────────────────────────────────────────────────────
  Widget _suggestionsList() {
    if (_loadingSuggestions) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 20, height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(_accent))),
          SizedBox(height: 12),
          Text('Getting AI suggestions…',
              style: TextStyle(color: _txtMuted, fontSize: 13)),
        ]),
      );
    }

    if (_suggestions.isEmpty) {
      return _emptyState(
        icon: Icons.lightbulb_outline_rounded,
        title: 'No suggestions right now',
        subtitle: 'Pull down to refresh',
      );
    }

    return RefreshIndicator(
      color: _accent,
      backgroundColor: _surface,
      onRefresh: _loadSuggestions,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          _aiEfficiencyCard(),
          const SizedBox(height: 16),
          ..._suggestions.map((s) => _suggestionCard(s)),
        ],
      ),
    );
  }

  Widget _aiEfficiencyCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderHi),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('AI EFFICIENCY',
                style: TextStyle(
                    color: _txtDim, fontSize: 10,
                    fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            const Spacer(),
            GestureDetector(
              onTap: _loadSuggestions,
              child: const Icon(Icons.refresh_rounded,
                  color: _txtDim, size: 16),
            ),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              _tasks.isEmpty
                  ? '0'
                  : '${((_tasks.where((t) => t.status == TaskStatus.completed).length / _tasks.length) * 100).round()}',
              style: const TextStyle(
                  color: _txt, fontSize: 40,
                  fontWeight: FontWeight.w800, height: 1),
            ),
            const Text('%',
                style: TextStyle(
                    color: _accent, fontSize: 18,
                    fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          Text('Tasks automated this session vs last.',
              style: const TextStyle(color: _txtMuted, fontSize: 12)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _tasks.isEmpty
                  ? 0
                  : _tasks
                          .where((t) => t.status == TaskStatus.completed)
                          .length /
                      _tasks.length,
              backgroundColor: _border,
              valueColor: const AlwaysStoppedAnimation(_accent),
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _suggestionCard(ScheduledTask task) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: _categoryColor(task.category).withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(task.emoji, style: const TextStyle(fontSize: 20)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title,
                    style: const TextStyle(
                        color: _txt, fontSize: 13,
                        fontWeight: FontWeight.w700),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Text(_formatTime(task.scheduledTime),
                    style: const TextStyle(
                        color: _txtMuted, fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _addSuggestion(task),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _accentDim,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _accent.withOpacity(0.2)),
              ),
              child: const Icon(Icons.add_rounded, color: _accent, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  // ── Task Detail Sheet ────────────────────────────────────────────────────────
  void _showTaskDetail(ScheduledTask task) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskDetailSheet(
        task: task,
        onComplete: () { _markComplete(task); Navigator.pop(context); },
        onDelete: () { _deleteTask(task); Navigator.pop(context); },
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────
  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 56, height: 56,
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: Icon(icon, color: _txtDim, size: 24),
        ),
        const SizedBox(height: 14),
        Text(title,
            style: const TextStyle(
                color: _txt, fontSize: 14,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(subtitle,
            style: const TextStyle(color: _txtMuted, fontSize: 12)),
      ]),
    );
  }

  Color _priorityColor(TaskPriority p) {
    switch (p) {
      case TaskPriority.high: return _red;
      case TaskPriority.low: return _green;
      default: return _amber;
    }
  }

  Color _categoryColor(TaskCategory c) {
    switch (c) {
      case TaskCategory.work: return _accent;
      case TaskCategory.health: return _green;
      case TaskCategory.finance: return _amber;
      case TaskCategory.learning: return _purple;
      case TaskCategory.personal: return _red;
      default: return _txtMuted;
    }
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskDay = DateTime(dt.year, dt.month, dt.day);
    final hour = dt.hour;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = hour >= 12 ? 'PM' : 'AM';
    final h = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    final timeStr = '$h:$min $ampm';

    if (taskDay == today) return 'Today · $timeStr';
    if (taskDay == today.add(const Duration(days: 1))) return 'Tomorrow · $timeStr';
    return '${dt.day}/${dt.month} · $timeStr';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Task Preview Sheet (shown after AI parses the input)
// ─────────────────────────────────────────────────────────────────────────────

class _TaskPreviewSheet extends StatelessWidget {
  final ScheduledTask task;
  final void Function(ScheduledTask) onConfirm;

  const _TaskPreviewSheet({required this.task, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      decoration: const BoxDecoration(
        color: _surfaceHi,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              width: 36, height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 20),
              decoration: BoxDecoration(
                  color: _border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          // Header
          Row(children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: _accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _accent.withOpacity(0.2)),
              ),
              child: Center(
                child: Text(task.emoji, style: const TextStyle(fontSize: 22)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('AI PARSED YOUR TASK',
                    style: TextStyle(
                        color: _accent, fontSize: 9,
                        fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                const SizedBox(height: 3),
                Text(task.title,
                    style: const TextStyle(
                        color: _txt, fontSize: 16,
                        fontWeight: FontWeight.w800),
                    maxLines: 2),
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          // Info row
          Wrap(spacing: 8, runSpacing: 8, children: [
            _chip(Icons.access_time_rounded, _formatDt(task.scheduledTime), _accent),
            _chip(Icons.timer_outlined, '${task.estimatedDuration}m', _txtMuted),
            _chip(Icons.flag_outlined, task.priority.name.toUpperCase(),
                _priorityColor(task.priority)),
            _chip(Icons.category_outlined, task.category.name, _purple),
          ]),
          if (task.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(task.description,
                style: const TextStyle(
                    color: _txtMuted, fontSize: 13, height: 1.5)),
          ],
          if (task.aiSuggestions.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('AI TIPS',
                style: TextStyle(
                    color: _txtDim, fontSize: 10,
                    fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            const SizedBox(height: 8),
            ...task.aiSuggestions.map((tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('›',
                    style: TextStyle(color: _accent, fontSize: 14)),
                const SizedBox(width: 8),
                Expanded(child: Text(tip,
                    style: const TextStyle(
                        color: _txtMuted, fontSize: 12, height: 1.5))),
              ]),
            )),
          ],
          const SizedBox(height: 20),
          // Buttons
          Row(children: [
            Expanded(
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: const Center(
                    child: Text('Cancel',
                        style: TextStyle(
                            color: _txtMuted, fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  onConfirm(task);
                },
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: _accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, color: _txt, size: 18),
                      SizedBox(width: 6),
                      Text('Schedule Task',
                          style: TextStyle(
                              color: _txt, fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 12),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
                color: color, fontSize: 11,
                fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Color _priorityColor(TaskPriority p) {
    switch (p) {
      case TaskPriority.high: return _red;
      case TaskPriority.low: return _green;
      default: return _amber;
    }
  }

  String _formatDt(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskDay = DateTime(dt.year, dt.month, dt.day);
    final hour = dt.hour;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = hour >= 12 ? 'PM' : 'AM';
    final h = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    final timeStr = '$h:$min $ampm';
    if (taskDay == today) return 'Today $timeStr';
    if (taskDay == today.add(const Duration(days: 1))) return 'Tomorrow $timeStr';
    return '${dt.day}/${dt.month} $timeStr';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Task Detail Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _TaskDetailSheet extends StatelessWidget {
  final ScheduledTask task;
  final VoidCallback onComplete;
  final VoidCallback onDelete;

  const _TaskDetailSheet({
    required this.task,
    required this.onComplete,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDone = task.status == TaskStatus.completed;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      decoration: const BoxDecoration(
        color: _surfaceHi,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36, height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 20),
              decoration: BoxDecoration(
                  color: _border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Row(children: [
            Text(task.emoji, style: const TextStyle(fontSize: 32)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(task.title,
                  style: TextStyle(
                      color: isDone ? _txtDim : _txt,
                      fontSize: 18, fontWeight: FontWeight.w800,
                      decoration: isDone
                          ? TextDecoration.lineThrough
                          : TextDecoration.none)),
            ),
          ]),
          const SizedBox(height: 16),
          if (task.description.isNotEmpty) ...[
            Text(task.description,
                style: const TextStyle(
                    color: _txtMuted, fontSize: 13, height: 1.6)),
            const SizedBox(height: 14),
          ],
          if (task.aiSuggestions.isNotEmpty) ...[
            const Text('AI SUGGESTIONS',
                style: TextStyle(
                    color: _txtDim, fontSize: 10,
                    fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            const SizedBox(height: 10),
            ...task.aiSuggestions.map((tip) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _accentDim,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _accent.withOpacity(0.15)),
              ),
              child: Row(children: [
                const Icon(Icons.lightbulb_outline_rounded,
                    color: _accent, size: 14),
                const SizedBox(width: 8),
                Expanded(child: Text(tip,
                    style: const TextStyle(
                        color: _txtMuted, fontSize: 12, height: 1.5))),
              ]),
            )),
            const SizedBox(height: 8),
          ],
          // Action buttons
          Row(children: [
            if (!isDone) ...[
              Expanded(
                child: GestureDetector(
                  onTap: onComplete,
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: _green.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _green.withOpacity(0.3)),
                    ),
                    child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_rounded, color: _green, size: 16),
                          SizedBox(width: 6),
                          Text('Done',
                              style: TextStyle(
                                  color: _green, fontSize: 13,
                                  fontWeight: FontWeight.w700)),
                        ]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: GestureDetector(
                onTap: onDelete,
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: _red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _red.withOpacity(0.3)),
                  ),
                  child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.delete_outline_rounded,
                            color: _red, size: 16),
                        SizedBox(width: 6),
                        Text('Delete',
                            style: TextStyle(
                                color: _red, fontSize: 13,
                                fontWeight: FontWeight.w700)),
                      ]),
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Extension helpers
// ─────────────────────────────────────────────────────────────────────────────

extension _DateTimeLocale on DateTime {
  String toLocaleDateString(String locale, {String? weekday}) {
    final days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return days[this.weekday - 1];
  }
}