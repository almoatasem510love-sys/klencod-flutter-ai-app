import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TaskMasterApp());
}

class AppTheme {
  static const Color background = Color(0xFF0D1117);
  static const Color surface = Color(0xFF161B22);
  static const Color surfaceAlt = Color(0xFF21262D);
  static const Color border = Color(0xFF30363D);
  static const Color primary = Color(0xFF1F6FEB);
  static const Color primaryLight = Color(0xFF58A6FF);
  static const Color success = Color(0xFF2EA043);
  static const Color danger = Color(0xFFCF222E);
  static const Color warning = Color(0xFFD29922);
  static const Color textPrimary = Color(0xFFE6EDF3);
  static const Color textMuted = Color(0xFF8B949E);

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(
          primary: primary,
          secondary: primaryLight,
          surface: surface,
          error: danger,
          onPrimary: Colors.white,
          onSurface: textPrimary,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: background,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: primary,
          foregroundColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surfaceAlt,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: primaryLight, width: 1.5),
          ),
        ),
      );
}

class Task {
  final String id;
  String title;
  bool done;
  final DateTime createdAt;

  Task({
    required this.id,
    required this.title,
    this.done = false,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['id'] as String,
        title: json['title'] as String,
        done: json['done'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class TaskMasterApp extends StatelessWidget {
  const TaskMasterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ai app',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const TaskHomePage(),
    );
  }
}

enum TaskFilter { all, active, completed }

class TaskHomePage extends StatefulWidget {
  const TaskHomePage({super.key});

  @override
  State<TaskHomePage> createState() => _TaskHomePageState();
}

class _TaskHomePageState extends State<TaskHomePage>
    with SingleTickerProviderStateMixin {
  static const String _storageKey = 'klencod_tasks_v1';

  final List<Task> _tasks = [];
  final TextEditingController _searchController = TextEditingController();
  TaskFilter _filter = TaskFilter.all;
  String _searchQuery = '';
  bool _loading = true;
  late AnimationController _fadeController;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _loadTasks();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTasks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = prefs.getString(_storageKey);
      if (data != null && data.isNotEmpty) {
        final list = jsonDecode(data) as List<dynamic>;
        _tasks.clear();
        _tasks.addAll(list.map((e) => Task.fromJson(e as Map<String, dynamic>)));
      }
    } catch (_) {}
    setState(() => _loading = false);
    _fadeController.forward();
  }

  Future<void> _saveTasks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = jsonEncode(_tasks.map((t) => t.toJson()).toList());
      await prefs.setString(_storageKey, data);
    } catch (_) {}
  }

  void _addTask(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _tasks.insert(
        0,
        Task(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          title: trimmed,
          createdAt: DateTime.now(),
        ),
      );
    });
    _saveTasks();
    HapticFeedback.lightImpact();
    _showSnack('تمت إضافة المهمة', success: true);
  }

  void _toggleTask(Task task) {
    setState(() => task.done = !task.done);
    _saveTasks();
    HapticFeedback.selectionClick();
  }

  void _deleteTask(Task task) {
    final index = _tasks.indexOf(task);
    if (index == -1) return;
    setState(() => _tasks.removeAt(index));
    _saveTasks();
    _showSnack(
      'تم حذف المهمة',
      actionLabel: 'تراجع',
      onAction: () {
        setState(() => _tasks.insert(index, task));
        _saveTasks();
      },
    );
  }

  void _clearCompleted() {
    final completed = _tasks.where((t) => t.done).toList();
    if (completed.isEmpty) {
      _showSnack('لا توجد مهام مكتملة');
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => _buildConfirmDialog(
        ctx,
        title: 'حذف المهام المكتملة',
        message: 'سيتم حذف ${completed.length} مهمة مكتملة. لا يمكن التراجع.',
        onConfirm: () {
          setState(() => _tasks.removeWhere((t) => t.done));
          _saveTasks();
          Navigator.pop(ctx);
          _showSnack('تم حذف ${completed.length} مهمة', success: true);
        },
      ),
    );
  }

  void _showSnack(String message,
      {String? actionLabel, VoidCallback? onAction, bool success = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              success ? Icons.check_circle_rounded : Icons.info_outline_rounded,
              color: success ? AppTheme.success : AppTheme.textPrimary,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: AppTheme.textPrimary),
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.surfaceAlt,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
        action: actionLabel != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: AppTheme.primaryLight,
                onPressed: onAction ?? () {},
              )
            : null,
      ),
    );
  }

  Widget _buildConfirmDialog(
    BuildContext ctx, {
    required String title,
    required String message,
    required VoidCallback onConfirm,
  }) {
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(title, style: const TextStyle(color: AppTheme.textPrimary)),
      content: Text(message, style: const TextStyle(color: AppTheme.textMuted)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء',
              style: TextStyle(color: AppTheme.textMuted)),
        ),
        TextButton(
          onPressed: onConfirm,
          child: const Text('تأكيد',
              style: TextStyle(
                  color: AppTheme.danger, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  void _openAddDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: const [
            Icon(Icons.add_task_rounded, color: AppTheme.primaryLight),
            SizedBox(width: 10),
            Text('مهمة جديدة',
                style: TextStyle(color: AppTheme.textPrimary)),
          ],
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) {
            _addTask(v);
            Navigator.pop(ctx);
          },
          decoration: const InputDecoration(
            hintText: 'اكتب المهمة...',
            prefixIcon: Icon(Icons.edit_rounded),
          ),
          style: const TextStyle(color: AppTheme.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء',
                style: TextStyle(color: AppTheme.textMuted)),
          ),
          FilledButton(
            onPressed: () {
              _addTask(controller.text);
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
  }

  List<Task> get _visibleTasks {
    Iterable<Task> result = _tasks;
    if (_filter == TaskFilter.active) {
      result = result.where((t) => !t.done);
    } else if (_filter == TaskFilter.completed) {
      result = result.where((t) => t.done);
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((t) => t.title.toLowerCase().contains(q));
    }
    return result.toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.primaryLight),
        ),
      );
    }

    final visible = _visibleTasks;
    final total = _tasks.length;
    final completed = _tasks.where((t) => t.done).length;
    final active = total - completed;
    final progress = total == 0 ? 0.0 : completed / total;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ai app'),
        actions: [
          if (completed > 0)
            IconButton(
              tooltip: 'حذف المكتملة',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: _clearCompleted,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('مهمة جديدة',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          _buildHeader(total, completed, active, progress),
          _buildSearchBar(),
          _buildFilters(total, active, completed),
          Expanded(
            child: visible.isEmpty
                ? _buildEmptyState()
                : _buildTaskList(visible),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(int total, int completed, int active, double progress) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1F6FEB), Color(0xFF0D419D)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withOpacity(0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.task_alt_rounded,
                    color: Colors.white, size: 28),
                const SizedBox(width: 10),
                Text(
                  total == 0 ? 'لا توجد مهام بعد' : 'مهامك',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _statChip('الإجمالي', total, Colors.white),
                _statChip('نشطة', active, AppTheme.warning),
                _statChip('مكتملة', completed, AppTheme.success),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progress),
                duration: const Duration(milliseconds: 600),
                builder: (_, value, __) => LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  backgroundColor: Colors.white24,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${(progress * 100).toStringAsFixed(0)}% إنجاز',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statChip(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v),
        style: const TextStyle(color: AppTheme.textPrimary),
        decoration: InputDecoration(
          hintText: 'بحث في المهام...',
          prefixIcon: const Icon(Icons.search_rounded,
              color: AppTheme.textMuted),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded,
                      color: AppTheme.textMuted),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildFilters(int total, int active, int completed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          _filterChip('الكل', TaskFilter.all, total),
          const SizedBox(width: 8),
          _filterChip('نشطة', TaskFilter.active, active),
          const SizedBox(width: 8),
          _filterChip('مكتملة', TaskFilter.completed, completed),
        ],
      ),
    );
  }

  Widget _filterChip(String label, TaskFilter filter, int count) {
    final selected = _filter == filter;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _filter = filter),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : AppTheme.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppTheme.primaryLight : AppTheme.border,
            ),
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  color: selected ? Colors.white : AppTheme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white70 : AppTheme.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskList(List<Task> visible) {
    return FadeTransition(
      opacity: _fadeController,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final task = visible[index];
          return _buildTaskItem(task);
        },
      ),
    );
  }

  Widget _buildTaskItem(Task task) {
    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppTheme.danger,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.centerRight,
        child: const Icon(Icons.delete_rounded,
            color: Colors.white, size: 26),
      ),
      confirmDismiss: (_) async {
        _deleteTask(task);
        return false;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: task.done
                ? AppTheme.success.withOpacity(0.4)
                : AppTheme.border,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _toggleTask(task),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: task.done
                          ? AppTheme.success
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: task.done
                            ? AppTheme.success
                            : AppTheme.textMuted,
                        width: 2,
                      ),
                    ),
                    child: task.done
                        ? const Icon(Icons.check_rounded,
                            color: Colors.white, size: 18)
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          style: TextStyle(
                            color: task.done
                                ? AppTheme.textMuted
                                : AppTheme.textPrimary,
                            fontSize: 15,
                            decoration: task.done
                                ? TextDecoration.lineThrough
                                : null,
                            decorationColor: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatDate(task.createdAt),
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: AppTheme.textMuted),
                    onPressed: () => _deleteTask(task),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inHours < 1) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inDays < 1) return 'منذ ${diff.inHours} ساعة';
    if (diff.inDays == 1) return 'أمس';
    return 'منذ ${diff.inDays} يوم';
  }

  Widget _buildEmptyState() {
    final String message;
    final IconData icon;
    if (_searchQuery.isNotEmpty) {
      message = 'لا توجد نتائج للبحث';
      icon = Icons.search_off_rounded;
    } else if (_filter == TaskFilter.completed) {
      message = 'لا توجد مهام مكتملة بعد';
      icon = Icons.check_circle_outline_rounded;
    } else if (_filter == TaskFilter.active) {
      message = 'كل المهام مكتملة!';
      icon = Icons.celebration_rounded;
    } else {
      message = 'ابدأ بإضافة مهمتك الأولى';
      icon = Icons.playlist_add_rounded;
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceAlt,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border),
            ),
            child: Icon(icon, size: 56, color: AppTheme.primaryLight),
          ),
          const SizedBox(height: 20),
          Text(
            message,
            style: const TextStyle(
              color: AppTheme.textMuted,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'استخدم الزر أدناه للبدء',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.3.2
  permission_handler: ^11.3.1
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RestartWidget(child: AiAgentApp()));
}

/// أداة لإعادة تشغيل التطبيق بالكامل من الجذر عند الضغط على "تفعيل"
class RestartWidget extends StatefulWidget {
  final Widget child;
  const RestartWidget({super.key, required this.child});

  static void restartApp(BuildContext context) {
    context.findAncestorStateOfType<_RestartWidgetState>()?.restartApp();
  }

  @override
  State<RestartWidget> createState() => _RestartWidgetState();
}

class _RestartWidgetState extends State<RestartWidget> {
  Key _key = UniqueKey();

  void restartApp() {
    setState(() {
      _key = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _key,
      child: widget.child,
    );
  }
}

/// نموذج إعدادات الـ Agent والمواقع
class AgentConfig {
  final bool firstLaunchDone;
  final String videoSite;
  final String imageSite;
  final String allInOneSite;
  final String defaultQuality;
  final bool autoSaveToGallery;
  final int activationCount;

  const AgentConfig({
    required this.firstLaunchDone,
    required this.videoSite,
    required this.imageSite,
    required this.allInOneSite,
    required this.defaultQuality,
    required this.autoSaveToGallery,
    required this.activationCount,
  });

  static const String _kFirstLaunch = 'first_launch_done';
  static const String _kVideoSite = 'agent_video_site';
  static const String _kImageSite = 'agent_image_site';
  static const String _kAllInOneSite = 'agent_all_in_one_site';
  static const String _kQuality = 'agent_default_quality';
  static const String _kAutoSave = 'agent_auto_save';
  static const String _kActivationCount = 'agent_activation_count';

  static Future<AgentConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AgentConfig(
      firstLaunchDone: prefs.getBool(_kFirstLaunch) ?? false,
      videoSite: prefs.getString(_kVideoSite) ?? '',
      imageSite: prefs.getString(_kImageSite) ?? '',
      allInOneSite: prefs.getString(_kAllInOneSite) ?? '',
      defaultQuality: prefs.getString(_kQuality) ?? 'HD (1080p)',
      autoSaveToGallery: prefs.getBool(_kAutoSave) ?? true,
      activationCount: prefs.getInt(_kActivationCount) ?? 0,
    );
  }

  Future<void> save({bool markFirstLaunchDone = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (markFirstLaunchDone || firstLaunchDone) {
      await prefs.setBool(_kFirstLaunch, true);
    }
    await prefs.setString(_kVideoSite, videoSite.trim());
    await prefs.setString(_kImageSite, imageSite.trim());
    await prefs.setString(_kAllInOneSite, allInOneSite.trim());
    await prefs.setString(_kQuality, defaultQuality);
    await prefs.setBool(_kAutoSave, autoSaveToGallery);
    await prefs.setInt(_kActivationCount, activationCount);
  }
}

/// منطق الـ Agent المسؤول عن اختيار الموقع وتنفيذ التوليد
enum GenerationType { image, video }

class AiAgentEngine {
  final AgentConfig config;
  const AiAgentEngine(this.config);

  /// يحدد الموقع الذي سيعتمد عليه الـ Agent حسب نوع المهمة
  String resolveTargetSite(GenerationType type) {
    if (config.allInOneSite.trim().isNotEmpty) {
      return config.allInOneSite.trim();
    }
    if (type == GenerationType.video && config.videoSite.trim().isNotEmpty) {
      return config.videoSite.trim();
    }
    if (type == GenerationType.image && config.imageSite.trim().isNotEmpty) {
      return config.imageSite.trim();
    }
    return '';
  }

  String sourceLabel(GenerationType type) {
    if (config.allInOneSite.trim().isNotEmpty) {
      return 'الموقع الشامل (${config.allInOneSite.trim()})';
    }
    if (type == GenerationType.video && config.videoSite.trim().isNotEmpty) {
      return 'موقع الفيديو (${config.videoSite.trim()})';
    }
    if (type == GenerationType.image && config.imageSite.trim().isNotEmpty) {
      return 'موقع الصور (${config.imageSite.trim()})';
    }
    return 'غير محدد — يرجى ضبطه في الإعدادات';
  }

  Future<String> runTask({
    required GenerationType type,
    required String prompt,
  }) async {
    final site = resolveTargetSite(type);
    if (site.isEmpty) {
      throw Exception(
        'لم يتم تحديد موقع مناسب في الإعدادات لهذا النوع من التوليد.',
      );
    }

    // محاكاة خطوات عمل الـ Agent (تحليل الطلب -> الاتصال بالموقع المحدد -> إنتاج النتيجة)
    await Future.delayed(const Duration(seconds: 2));

    final kindText = type == GenerationType.video ? 'فيديو بالذكاء الاصطناعي' : 'صورة بالذكاء الاصطناعي';
    return 'نجح الـ Agent في تجهيز $kindText\n'
        '• الموقع المعتمد: $site\n'
        '• الجودة: ${config.defaultQuality}\n'
        '• الحفظ التلقائي: ${config.autoSaveToGallery ? "مفعّل" : "معطّل"}\n'
        '• الوصف (Prompt): "$prompt"';
  }
}

/// التطبيق الرئيسي
class AiAgentApp extends StatelessWidget {
  const AiAgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Media Agent',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const BootstrapScreen(),
    );
  }
}

/// شاشة التحميل الأولية: تتحقق من أول دخول وتقرأ إعدادات الـ Agent بعد كل إعادة تشغيل
class BootstrapScreen extends StatefulWidget {
  const BootstrapScreen({super.key});

  @override
  State<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<BootstrapScreen> {
  late Future<AgentConfig> _configFuture;

  @override
  void initState() {
    super.initState();
    _configFuture = AgentConfig.load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AgentConfig>(
      future: _configFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final config = snapshot.data!;
        if (!config.firstLaunchDone) {
          return PermissionsOnboardingScreen(initialConfig: config);
        }
        return HomeAgentScreen(config: config);
      },
    );
  }
}

/// شاشة طلب الأذونات للمرة الأولى قبل إظهار الواجهة الرئيسية
class PermissionsOnboardingScreen extends StatefulWidget {
  final AgentConfig initialConfig;
  const PermissionsOnboardingScreen({super.key, required this.initialConfig});

  @override
  State<PermissionsOnboardingScreen> createState() => _PermissionsOnboardingScreenState();
}

class _PermissionsOnboardingScreenState extends State<PermissionsOnboardingScreen> {
  bool _requesting = false;
  String? _statusMessage;

  Future<void> _requestPermissionsAndEnter() async {
    setState(() {
      _requesting = true;
      _statusMessage = 'جاري طلب الأذونات اللازمة...';
    });

    try {
      // طلب أذونات الوصول للملفات/الصور/الفيديو والإشعارات
      final statuses = await [
        Permission.photos,
        Permission.videos,
        Permission.storage,
        Permission.notification,
      ].request();

      final anyPermanentlyDenied = statuses.values.any((s) => s.isPermanentlyDenied);
      if (anyPermanentlyDenied) {
        setState(() {
          _statusMessage = 'بعض الأذونات مرفوضة بشكل دائم. يمكنك فتح إعدادات النظام أو المتابعة.';
        });
      }
    } catch (_) {
      // في حال تشغيل الكود على بيئة لا تدعم بعض الأذونات مباشرة
    }

    final updated = AgentConfig(
      firstLaunchDone: true,
      videoSite: widget.initialConfig.videoSite,
      imageSite: widget.initialConfig.imageSite,
      allInOneSite: widget.initialConfig.allInOneSite,
      defaultQuality: widget.initialConfig.defaultQuality,
      autoSaveToGallery: widget.initialConfig.autoSaveToGallery,
      activationCount: widget.initialConfig.activationCount,
    );
    await updated.save(markFirstLaunchDone: true);

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => HomeAgentScreen(config: updated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مرحباً بك — إعداد الأذونات')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.security_update_good, size: 72, color: Colors.indigo),
            const SizedBox(height: 16),
            const Text(
              'تهيئة التطبيق للمرة الأولى',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'يحتاج التطبيق إلى الأذونات التالية ليتمكن الـ Agent من حفظ الصور والفيديوهات المولّدة وإشعارك عند اكتمال العمل.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            const Card(
              child: ListTile(
                leading: Icon(Icons.perm_media),
                title: Text('الصور والفيديوهات والملفات'),
                subtitle: Text('لحفظ وتصدير المخرجات التي يصنعها الذكاء الاصطناعي'),
              ),
            ),
            const Card(
              child: ListTile(
                leading: Icon(Icons.notifications_active),
                title: Text('الإشعارات'),
                subtitle: Text('لتنبيهك عند انتهاء توليد الفيديو أو الصورة'),
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(_statusMessage!, textAlign: TextAlign.center),
            ],
            const Spacer(),
            if (_statusMessage != null)
              OutlinedButton(
                onPressed: openAppSettings,
                child: const Text('فتح إعدادات النظام للأذونات'),
              ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _requesting ? null : _requestPermissionsAndEnter,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(_requesting ? 'جاري التفعيل...' : 'منح الأذونات والدخول للواجهة'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// الواجهة الرئيسية لصناعة الصور والفيديوهات عبر الـ Agent
class HomeAgentScreen extends StatefulWidget {
  final AgentConfig config;
  const HomeAgentScreen({super.key, required this.config});

  @override
  State<HomeAgentScreen> createState() => _HomeAgentScreenState();
}

class _HomeAgentScreenState extends State<HomeAgentScreen> {
  final _promptController = TextEditingController();
  late final AiAgentEngine _agent;
  GenerationType _selectedType = GenerationType.image;
  bool _isGenerating = false;
  String? _resultOutput;

  @override
  void initState() {
    super.initState();
    _agent = AiAgentEngine(widget.config);
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب وصفاً لما تريد صنعه أولاً')),
      );
      return;
    }

    setState(() {
      _isGenerating = true;
      _resultOutput = null;
    });

    try {
      final res = await _agent.runTask(type: _selectedType, prompt: prompt);
      setState(() => _resultOutput = res);
    } catch (e) {
      setState(() => _resultOutput = 'تنبيه: ${e.toString().replaceFirst("Exception: ", "")}');
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeSourceText = _agent.sourceLabel(_selectedType);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Agent — صور وفيديو'),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(currentConfig: widget.config),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'حالة الـ Agent: جاهز (عدد مرات التفعيل: ${widget.config.activationCount})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text('المصدر المعتمد حالياً: $activeSourceText'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<GenerationType>(
            segments: const [
              ButtonSegment(
                value: GenerationType.image,
                label: Text('صنع صورة'),
                icon: Icon(Icons.image),
              ),
              ButtonSegment(
                value: GenerationType.video,
                label: Text('صنع فيديو'),
                icon: Icon(Icons.videocam),
              ),
            ],
            selected: {_selectedType},
            onSelectionChanged: (set) {
              setState(() => _selectedType = set.first);
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _promptController,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: _selectedType == GenerationType.image
                  ? 'اكتب وصف الصورة المطلوبة بالذكاء الاصطناعي'
                  : 'اكتب وصف الفيديو المطلوب بالذكاء الاصطناعي',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _isGenerating ? null : _generate,
            icon: _isGenerating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                _isGenerating
                    ? 'الـ Agent يقوم بالتوليد...'
                    : (_selectedType == GenerationType.image ? 'توليد الصورة' : 'توليد الفيديو'),
              ),
            ),
          ),
          if (_resultOutput != null) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_resultOutput!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// صفحة الإعدادات وفي نهايتها خانات المواقع الثلاثة وزر "تفعيل" الذي يعيد تشغيل التطبيق
class SettingsScreen extends StatefulWidget {
  final AgentConfig currentConfig;
  const SettingsScreen({super.key, required this.currentConfig});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _videoSiteController;
  late final TextEditingController _imageSiteController;
  late final TextEditingController _allInOneSiteController;
  late String _quality;
  late bool _autoSave;
  bool _activating = false;

  @override
  void initState() {
    super.initState();
    _videoSiteController = TextEditingController(text: widget.currentConfig.videoSite);
    _imageSiteController = TextEditingController(text: widget.currentConfig.imageSite);
    _allInOneSiteController = TextEditingController(text: widget.currentConfig.allInOneSite);
    _quality = widget.currentConfig.defaultQuality;
    _autoSave = widget.currentConfig.autoSaveToGallery;
  }

  @override
  void dispose() {
    _videoSiteController.dispose();
    _imageSiteController.dispose();
    _allInOneSiteController.dispose();
    super.dispose();
  }

  Future<void> _onActivatePressed() async {
    setState(() => _activating = true);

    final newConfig = AgentConfig(
      firstLaunchDone: true,
      videoSite: _videoSiteController.text,
      imageSite: _imageSiteController.text,
      allInOneSite: _allInOneSiteController.text,
      defaultQuality: _quality,
      autoSaveToGallery: _autoSave,
      activationCount: widget.currentConfig.activationCount + 1,
    );

    await newConfig.save(markFirstLaunchDone: true);

    if (!mounted) return;
    // إعادة تشغيل التطبيق بالكامل ليقرأ الإعدادات الجديدة من البداية
    RestartWidget.restartApp(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'الإعدادات العامة للتطبيق',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _quality,
            decoration: const InputDecoration(
              labelText: 'جودة الإخراج الافتراضية',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'Standard (720p)', child: Text('Standard (720p)')),
              DropdownMenuItem(value: 'HD (1080p)', child: Text('HD (1080p)')),
              DropdownMenuItem(value: '4K Ultra', child: Text('4K Ultra')),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _quality = val);
            },
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('حفظ المخرجات تلقائياً'),
            subtitle: const Text('حفظ الصور والفيديوهات بعد التوليد'),
            value: _autoSave,
            onChanged: (val) => setState(() => _autoSave = val),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.admin_panel_settings),
            title: const Text('إعادة فحص أذونات التطبيق'),
            subtitle: const Text('فتح إعدادات الأذونات في النظام'),
            onTap: openAppSettings,
          ),

          const Divider(height: 36, thickness: 1.5),

          // نهاية الإعدادات: خانات المواقع الثلاثة وزر "تفعيل"
          const Text(
            'تخصيص مواقع الـ Agent (نهاية الإعدادات)',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _videoSiteController,
            decoration: const InputDecoration(
              labelText: 'موقع صنع الفيديوهات بالذكاء الاصطناعي',
              hintText: 'مثال: runway أو kling أو رابط الموقع',
              prefixIcon: Icon(Icons.movie_creation),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _imageSiteController,
            decoration: const InputDecoration(
              labelText: 'موقع صنع الصور بالذكاء الاصطناعي',
              hintText: 'مثال: midjourney أو flux أو رابط الموقع',
              prefixIcon: Icon(Icons.brush),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _allInOneSiteController,
            decoration: const InputDecoration(
              labelText: 'موقع واحد يعمل كل شيء (صور + فيديو)',
              hintText: 'إذا وُجد موقع شامل يعتمد عليه الـ Agent للكل',
              prefixIcon: Icon(Icons.hub),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _activating ? null : _onActivatePressed,
              icon: const Icon(Icons.power_settings_new),
              label: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  _activating ? 'جاري التفعيل وإعادة التشغيل...' : 'تفعيل',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
