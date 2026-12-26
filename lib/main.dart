import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

void main() async {  //앱 실행
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget { 
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '학습 플래너',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F5F2),
        fontFamily: 'NotoSans',
      ),
      home: const HomePage(),
    );
  }
}

class Todo {
  String title;
  String subject;
  bool isDone;
  Color bgColor;
  IconData icon;
  int estimatedMinutes;

  int elapsedSeconds;
  bool isRunning;
  Timer? timer;
  int? startTimestamp;

  Todo({
    required this.title,
    required this.subject,
    this.isDone = false,
    required this.bgColor,
    required this.icon,
    this.estimatedMinutes = 30,
    this.elapsedSeconds = 0,
    this.isRunning = false,
    this.timer,
    this.startTimestamp,
  });

  int get currentElapsedSeconds {
    if (isRunning && startTimestamp != null) {
      final runningSeconds =
          (DateTime.now().millisecondsSinceEpoch - startTimestamp!) ~/ 1000;
      return elapsedSeconds + (runningSeconds < 0 ? 0 : runningSeconds);
    }
    return elapsedSeconds;
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'subject': subject,
      'isDone': isDone,
      'elapsedSeconds': elapsedSeconds,
      'estimatedMinutes': estimatedMinutes,
      'isRunning': isRunning,
      'startTimestamp': startTimestamp,
    };
  }

  factory Todo.fromJson(Map<String, dynamic> json) {
    final subject = json['subject'] as String;
    final style = subjectStyles[subject] ?? subjectStyles['기타']!;
    return Todo(
      title: json['title'] as String,
      subject: subject,
      isDone: json['isDone'] as bool,
      bgColor: style['color'] as Color,
      icon: style['icon'] as IconData,
      elapsedSeconds: json['elapsedSeconds'] as int,
      estimatedMinutes: json['estimatedMinutes'] as int? ?? 30,
      isRunning: json['isRunning'] as bool? ?? false,
      startTimestamp: json['startTimestamp'] as int?,
    );
  }
}


class SimpleTask {
  String title;
  bool isDone;

  SimpleTask({required this.title, this.isDone = false});

  Map<String, dynamic> toJson() {
    return {'title': title, 'isDone': isDone};
  }

  factory SimpleTask.fromJson(Map<String, dynamic> json) {
    return SimpleTask(
      title: json['title'] as String,
      isDone: json['isDone'] as bool,
    );
  }
}

const subjectStyles = {
  '수학': {'color': Color(0xFFBEE3F8), 'icon': Icons.calculate_rounded},
  '영어': {'color': Color(0xFFD6BCFA), 'icon': Icons.language_rounded},
  '국어': {'color': Color(0xFFFED7D7), 'icon': Icons.menu_book_rounded},
  '과학': {'color': Color(0xFFC6F6D5), 'icon': Icons.science_rounded},
  '사회': {'color': Color(0xFFFEEBC8), 'icon': Icons.public_rounded},
  '기타': {'color': Color(0xFFE2E8F0), 'icon': Icons.edit_note_rounded},
};

const timetableColors = [
  Color.fromARGB(255, 205, 231, 246),
  Color.fromARGB(255, 219, 197, 248),
  Color.fromARGB(255, 249, 219, 219),
  Color.fromARGB(255, 207, 244, 219),
  Color.fromARGB(255, 251, 238, 213),
  Color.fromARGB(255, 250, 250, 250),
];

const timetableExtraColors = [
  Color(0xFF90CDF4),
  Color(0xFFB794F4),
  Color(0xFFFC8181),
  Color(0xFF9AE6B4),
  Color(0xFFF6AD55),
  Color.fromARGB(255, 198, 207, 217),
  Color(0xFF63B3ED),
  Color(0xFF805AD5),
  Color(0xFFF56565),
  Color(0xFF48BB78),
  Color(0xFFED8936),
  Color.fromARGB(255, 99, 115, 129),
];

class TimeWarningInfo {
  final Color color;
  final IconData icon;
  final String message;

  TimeWarningInfo({required this.color, required this.icon, required this.message});
}



class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final List<Todo> _todos = [];
  List<SimpleTask> _simpleTasks = [];
  Map<String, bool> _completionHistory = {};
  final _titleController = TextEditingController();
  final _simpleTaskController = TextEditingController();
  String _selectedSubject = '수학';
  int _selectedHours = 0;
  int _selectedMinutes = 30;

  int _selectedCardIndex = 0; // 0 = 학업계획, 1 = 할 일
  final PageController _cardController = PageController();

  String? _lastCheckedDate;
  Timer? _clockTimer;

  static const _historyStorageKey = 'completion_history';
  static const _todosStorageKey = 'saved_todos';
  static const _todosDateStorageKey = 'saved_todos_date';
  static const _simpleTasksStorageKey = 'saved_simple_tasks';
  static const _simpleTasksDateStorageKey = 'saved_simple_tasks_date';

  @override
  void initState() { 
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCompletionHistory();
    _loadTodos().then((_) {
      if (_todos.isEmpty && _simpleTasks.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showAddSheet();
        });
      }
    });
    _loadSimpleTasks();
    _lastCheckedDate = _todayKey();
    _scheduleMidnightCheck();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) { 
    if (state == AppLifecycleState.resumed) {
      _checkDateChange();
      _scheduleMidnightCheck();
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final todo in _todos) {
      todo.timer?.cancel();
    }
    _clockTimer?.cancel();
    _titleController.dispose();
    _simpleTaskController.dispose();
    _cardController.dispose();
    super.dispose();
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  String _formatTime(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    } else {
      return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
  }

  String _formatEstimatedTime(int totalMinutes) {
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours > 0 && minutes > 0) {
      return '$hours시간 $minutes분';
    } else if (hours > 0) {
      return '$hours시간';
    } else {
      return '$minutes분';
    }
  }

  TimeWarningInfo _getTimeWarningInfo(int totalMinutes) {
    if (totalMinutes > 600) {
      return TimeWarningInfo(
        color: const Color(0xFFE53E5C),
        icon: Icons.warning_amber_rounded,
        message: '과도한 공부 시간은 오히려 공부 효율을 떨어뜨릴 수 있어요',
      );
    } else if (totalMinutes > 360) {
      return TimeWarningInfo(
        color: Colors.orange,
        icon: Icons.info_outline_rounded,
        message: '조금 힘들 수 있어요',
      );
    } else {
      return TimeWarningInfo(
        color: Colors.black54,
        icon: Icons.check_circle_outline_rounded,
        message: '적당한 학습량이에요',
      );
    }
  }

  Future<void> _loadCompletionHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_historyStorageKey);
    if (jsonString != null) {
      final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
      setState(() {
        _completionHistory = decoded.map((key, value) => MapEntry(key, value as bool));
      });
    }
  }

  Future<void> _saveCompletionHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_historyStorageKey, jsonEncode(_completionHistory));
  }

  void _updateCompletionRecord() {
    _completionHistory[_todayKey()] = _todos.isNotEmpty && _todos.every((t) => t.isDone);
    _saveCompletionHistory();
  }

  Future<void> _loadTodos() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString(_todosDateStorageKey);

    if (savedDate != _todayKey()) {
      await prefs.remove(_todosStorageKey);
      await prefs.remove(_todosDateStorageKey);
      return;
    }

    final jsonString = prefs.getString(_todosStorageKey);
    if (jsonString == null) return;

    final decoded = jsonDecode(jsonString) as List<dynamic>;
    setState(() {
      _todos.clear();
      _todos.addAll(decoded.map((item) => Todo.fromJson(item as Map<String, dynamic>)));
    });

    for (final todo in _todos) {
      if (todo.isRunning) {
        todo.timer = Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() {});
          _syncNotification();
        });
      }
    }

    _syncNotification();
  }

  Future<void> _saveTodos() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = _todos.map((t) => t.toJson()).toList();
    await prefs.setString(_todosStorageKey, jsonEncode(jsonList));
    await prefs.setString(_todosDateStorageKey, _todayKey());
  }

  Future<void> _loadSimpleTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString(_simpleTasksDateStorageKey);

    if (savedDate != _todayKey()) {
      await prefs.remove(_simpleTasksStorageKey);
      await prefs.remove(_simpleTasksDateStorageKey);
      return;
    }

    final jsonString = prefs.getString(_simpleTasksStorageKey);
    if (jsonString == null) return;

    final decoded = jsonDecode(jsonString) as List<dynamic>;
    setState(() {
      _simpleTasks = decoded.map((item) => SimpleTask.fromJson(item as Map<String, dynamic>)).toList();
    });
  }

  Future<void> _saveSimpleTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = _simpleTasks.map((t) => t.toJson()).toList();
    await prefs.setString(_simpleTasksStorageKey, jsonEncode(jsonList));
    await prefs.setString(_simpleTasksDateStorageKey, _todayKey());
  }

  void _addSimpleTask() {
    final title = _simpleTaskController.text.trim();
    if (title.isEmpty) return;
    setState(() {
      _simpleTasks.add(SimpleTask(title: title));
    });
    _saveSimpleTasks();
    _simpleTaskController.clear();
    Navigator.pop(context);
  }

  void _removeSimpleTask(int index) {
    setState(() {
      _simpleTasks.removeAt(index);
    });
    _saveSimpleTasks();
  }

  void _toggleSimpleTask(int index) {
    setState(() {
      _simpleTasks[index].isDone = !_simpleTasks[index].isDone;
    });
    _saveSimpleTasks();
  }

  void _scheduleMidnightCheck() {
    _clockTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final duration = nextMidnight.difference(now) + const Duration(seconds: 2);

    _clockTimer = Timer(duration, () {
      _checkDateChange();
      _scheduleMidnightCheck();
    });
  }

  void _checkDateChange() {
    final today = _todayKey();
    if (_lastCheckedDate != null && _lastCheckedDate != today) {
      setState(() {
        for (final todo in _todos) {
          todo.timer?.cancel();
        }
        _todos.clear();
        _simpleTasks.clear();
      });
      _saveTodos();
      _saveSimpleTasks();
    }
    _lastCheckedDate = today;
  }

  Future<void> _syncNotification() async {
    Todo? activeTodo;
    for (final t in _todos) {
      if (t.isRunning) {
        if (activeTodo == null ||
            (t.startTimestamp ?? 0) > (activeTodo.startTimestamp ?? 0)) {
          activeTodo = t;
        }
      }
    }

    try {
      if (activeTodo != null) {
        await NotificationService.instance.showRunning(
          title: activeTodo.title,
          elapsedSeconds: activeTodo.currentElapsedSeconds,
        );
      } else {
        await NotificationService.instance.cancel();
      }
    } catch (e) {
      debugPrint('알림 동기화 실패: $e');
    }
  }

  void _toggleTimer(Todo todo) {
    if (todo.isRunning) {
      todo.elapsedSeconds = todo.currentElapsedSeconds;
      todo.startTimestamp = null;
      todo.timer?.cancel();
      setState(() => todo.isRunning = false);
      _saveTodos();
      _syncNotification();
    } else {
      setState(() {
        // 다른 할 일이 실행 중이면 먼저 정지시킨다 (동시에 하나만 실행)
        for (final other in _todos) {
          if (other.isRunning && other != todo) {
            other.elapsedSeconds = other.currentElapsedSeconds;
            other.startTimestamp = null;
            other.timer?.cancel();
            other.isRunning = false;
          }
        }
        todo.startTimestamp = DateTime.now().millisecondsSinceEpoch;
        todo.isRunning = true;
      });
      _saveTodos();
      _syncNotification();

      todo.timer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {});
        _syncNotification();
      });
    }
  }

  void _resetTimer(Todo todo) {
    todo.timer?.cancel();
    setState(() {
      todo.isRunning = false;
      todo.elapsedSeconds = 0;
      todo.startTimestamp = null;
    });
    _saveTodos();
    _syncNotification();
  }

  void _addTodo() {
    if (_titleController.text.isEmpty) return;
    final style = subjectStyles[_selectedSubject]!;
    setState(() {
      _todos.add(Todo(
        title: _titleController.text,
        subject: _selectedSubject,
        bgColor: style['color'] as Color,
        icon: style['icon'] as IconData,
        estimatedMinutes: _selectedHours * 60 + _selectedMinutes,
      ));
      _updateCompletionRecord();
    });
    _saveTodos();
    _titleController.clear();
    _selectedSubject = '수학';
    _selectedHours = 0;
    _selectedMinutes = 0;
    Navigator.pop(context);
  }

  void _removeTodo(int index) {
    _todos[index].timer?.cancel();
    setState(() {
      _todos.removeAt(index);
      _updateCompletionRecord();
    });
    _saveTodos();
    _syncNotification();
  }

  Widget _buildStepperButton({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 25,
        height: 25,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.black, width: 1.5),
        ),
        child: Icon(icon, size: 13, color: Colors.black87),
      ),
    );
  }

  void _showCompletionDialog(int completedCount, int totalElapsedSeconds) {
    List<String> parts = _formatTime(totalElapsedSeconds).split(':');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Colors.black, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.celebration_rounded, color: Color(0xFFE53E5C), size: 64),
              const SizedBox(height: 16),
              const Text('오늘의 계획 달성!',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                parts.length == 3
                    ? '완료한 계획: $completedCount개\n총 학습 시간: ${int.parse(parts[0])}시간 ${int.parse(parts[1])}분'
                    : '완료한 계획: $completedCount개\n총 학습 시간: ${int.parse(parts[0])}분',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53E5C),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('확인', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => CalendarPage(completionHistory: _completionHistory),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 195, 241, 175),
                    foregroundColor: Colors.black87,
                  ),
                  child: const Text('계획 달성 기록 보기', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddSheet() {
    // 지금 보고 있는 카드에 따라 다른 입력창을 띄움
    if (_selectedCardIndex == 1) {
      _showAddSimpleTaskSheet();
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: Colors.black, width: 2),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 28,
            bottom: MediaQuery.of(context).viewInsets.bottom + 28,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('학업 계획 추가',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              const Text('과목', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: subjectStyles.keys.map((subject) {
                  final isSelected = _selectedSubject == subject;
                  final color = subjectStyles[subject]!['color'] as Color;
                  return GestureDetector(
                    onTap: () => setSheetState(() => _selectedSubject = subject),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? color : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.black,
                          width: isSelected ? 2.5 : 1.5,
                        ),
                      ),
                      child: Text(subject,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              const Text('내용', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
              const SizedBox(height: 10),
              TextField(
                controller: _titleController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '예: 수학 3단원 문제 풀기',
                  filled: true,
                  fillColor: const Color(0xFFF7F5F2),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Colors.black, width: 1.5),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Colors.black, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('예상 소요시간', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F5F2),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildStepperButton(
                      icon: Icons.remove_rounded,
                      onTap: () => setSheetState(() {
                        if (_selectedHours > 0) _selectedHours--;
                      }),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text('$_selectedHours시간',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    _buildStepperButton(
                      icon: Icons.add_rounded,
                      onTap: () => setSheetState(() => _selectedHours++),
                    ),
                    const SizedBox(width: 12),
                    const Text(':', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 12),
                    _buildStepperButton(
                      icon: Icons.remove_rounded,
                      onTap: () => setSheetState(() {
                        if (_selectedMinutes == 0 && _selectedHours > 0) {
                          _selectedHours--;
                          _selectedMinutes = 55;
                        } else if (_selectedMinutes > 0) {
                          _selectedMinutes -= 5;
                        }
                      }),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text('$_selectedMinutes분',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    _buildStepperButton(
                      icon: Icons.add_rounded,
                      onTap: () => setSheetState(() {
                        _selectedMinutes += 5;
                        if (_selectedMinutes >= 60) {
                          _selectedMinutes = 0;
                          _selectedHours++;
                        }
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _addTodo,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53E5C),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                      side: const BorderSide(color: Colors.black, width: 2),
                    ),
                  ),
                  child: const Text('추가하기',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddSimpleTaskSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: Colors.black, width: 2),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          left: 24, right: 24, top: 28,
          bottom: MediaQuery.of(context).viewInsets.bottom + 28,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('할 일 추가',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            TextField(
              controller: _simpleTaskController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '예: 프린트물 챙기기',
                filled: true,
                fillColor: const Color(0xFFF7F5F2),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Colors.black, width: 1.5),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Colors.black, width: 2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _addSimpleTask,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE53E5C),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                    side: const BorderSide(color: Colors.black, width: 2),
                  ),
                ),
                child: const Text('추가하기',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 학업계획 카드 내용 ──
  Widget _buildTodoCard(String dateStr) {
    final done = _todos.where((t) => t.isDone).length;
    final total = _todos.length;
    final progress = total == 0 ? 0.0 : done / total;
    final totalEstimatedMinutes = _todos.fold(0, (sum, t) => sum + t.estimatedMinutes);
    final timeWarning = _getTimeWarningInfo(totalEstimatedMinutes);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 191, 222, 255),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.black, width: 2.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dateStr,
              style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(total == 0 ? '계획을 추가하세요' : (progress == 1.0 && total > 0 ? '학습 완료' : '오늘의 학습 진행률'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(total != 0 ? '$done / $total 완료' : '',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${(progress * 100).toInt()}%',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              if (progress == 1.0 && total > 0)
                const Icon(Icons.celebration_rounded, color: Color(0xFFE53E5C), size: 28),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOut,
              builder: (context, value, child) {
                return LinearProgressIndicator(
                  value: value,
                  minHeight: 12,
                  backgroundColor: Colors.white.withValues(alpha: 0.5),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.black87),
                );
              },
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Tooltip(
                  message: timeWarning.message,
                  triggerMode: TooltipTriggerMode.tap,
                  child: Icon(timeWarning.icon, size: 16, color: timeWarning.color),
                ),
                const SizedBox(width: 6),
                Text(
                  '오늘 예상 학습시간: ${_formatEstimatedTime(totalEstimatedMinutes)}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: timeWarning.color),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── 심플 할일 카드 내용 ──
  Widget _buildSimpleTaskCard(String dateStr) {
    final done = _simpleTasks.where((t) => t.isDone).length;
    final total = _simpleTasks.length;
    final progress = total == 0 ? 0.0 : done / total;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9B3),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.black, width: 2.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dateStr,
              style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(total == 0 ? '할 일을 추가하십시오' : (progress == 1.0 ? '할 일 완료' : '오늘의 할 일'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(total != 0 ? '$done / $total 완료' : '',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${(progress * 100).toInt()}%',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              if (progress == 1.0 && total > 0)
                const Icon(Icons.celebration_rounded, color: Color(0xFFE53E5C), size: 28),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOut,
              builder: (context, value, child) {
                return LinearProgressIndicator(
                  value: value,
                  minHeight: 12,
                  backgroundColor: Colors.white.withValues(alpha: 0.5),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.black87),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardIndicator() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(2, (index) {
        final isActive = _selectedCardIndex == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: isActive ? 20 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFFE53E5C) : Colors.black26,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final dateStr = '${now.month}월 ${now.day}일 (${weekdays[now.weekday - 1]})';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.school_outlined, color: Colors.black87),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const TimetablePage(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month_rounded, color: Colors.black87),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => CalendarPage(completionHistory: _completionHistory),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            SizedBox(
              height: 210,
              child: PageView(
                controller: _cardController,
                onPageChanged: (index) => setState(() => _selectedCardIndex = index),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal:2.0),
                    child: _buildTodoCard(dateStr),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal:2.0),
                    child: _buildSimpleTaskCard(dateStr),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildCardIndicator(),
            const SizedBox(height: 24),
            Text(_selectedCardIndex == 0 ? '학업 계획' : '할 일 목록',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            if (_selectedCardIndex == 0) ...[
              if (_todos.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.checklist_rounded, size: 56, color: Colors.black26),
                        const SizedBox(height: 10),
                        const Text('학업 계획을 추가해보세요!',
                            style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                )
              else
                ..._todos.asMap().entries.map((entry) {
                  final index = entry.key;
                  final todo = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: todo.isRunning ? const Color(0xFFE53E5C) : Colors.black,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () {
                                final wasComplete = _todos.isNotEmpty && _todos.every((t) => t.isDone);

                                setState(() {
                                  todo.isDone = !todo.isDone;
                                  if (todo.isDone && todo.isRunning) {
                                    todo.elapsedSeconds = todo.currentElapsedSeconds;
                                    todo.startTimestamp = null;
                                    todo.timer?.cancel();
                                    todo.isRunning = false;
                                  }
                                  _updateCompletionRecord();
                                });
                                _saveTodos();
                                _syncNotification();

                                final isNowComplete = _todos.isNotEmpty && _todos.every((t) => t.isDone);
                                if (!wasComplete && isNowComplete) {
                                  final completedCount = _todos.length;
                                  final totalElapsedSeconds =
                                      _todos.fold(0, (sum, t) => sum + t.currentElapsedSeconds);
                                  _showCompletionDialog(completedCount, totalElapsedSeconds);
                                }
                              },
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: todo.bgColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.black, width: 1.5),
                                ),
                                child: Icon(
                                  todo.isDone ? Icons.check_rounded : todo.icon,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    todo.title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      decoration: todo.isDone ? TextDecoration.lineThrough : null,
                                      color: todo.isDone ? Colors.black38 : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${todo.subject} · ${_formatEstimatedTime(todo.estimatedMinutes)}',
                                    style: const TextStyle(color: Colors.black45, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: Colors.black38),
                              onPressed: () => _removeTodo(index),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const Divider(height: 1, color: Color(0xFFEDEDED)),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onLongPress: () => _resetTimer(todo),
                              child: Row(
                                children: [
                                  Icon(Icons.timer_rounded,
                                      size: 18,
                                      color: todo.isRunning ? const Color(0xFFE53E5C) : Colors.black45),
                                  const SizedBox(width: 6),
                                  Text(
                                    _formatTime(todo.currentElapsedSeconds),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: todo.isRunning ? const Color(0xFFE53E5C) : Colors.black54,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: todo.isDone ? null : () => _toggleTimer(todo),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: todo.isDone
                                      ? Colors.grey.shade300
                                      : (todo.isRunning ? const Color(0xFFE53E5C) : const Color(0xFFF7F5F2)),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.black, width: 1.5),
                                ),
                                child: Icon(
                                  todo.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  size: 20,
                                  color: todo.isDone
                                      ? Colors.grey.shade500
                                      : (todo.isRunning ? Colors.white : Colors.black87),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
            ] else ...[
              if (_simpleTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 56, color: Colors.black26),
                        const SizedBox(height: 10),
                        const Text('할 일을 추가해보세요!',
                            style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                )
              else
                ..._simpleTasks.asMap().entries.map((entry) {
                  final index = entry.key;
                  final task = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.black, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => _toggleSimpleTask(index),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: task.isDone ? const Color(0xFFFFE9B3) : Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.black, width: 1.5),
                            ),
                            child: task.isDone
                                ? const Icon(Icons.check_rounded, size: 18, color: Colors.black87)
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            task.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: task.isDone ? TextDecoration.lineThrough : null,
                              color: task.isDone ? Colors.black38 : Colors.black87,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.black38),
                          onPressed: () => _removeSimpleTask(index),
                        ),
                      ],
                    ),
                  );
                }),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddSheet,
        backgroundColor: const Color(0xFFE53E5C),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: const BorderSide(color: Colors.black, width: 2),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(_selectedCardIndex == 0 ? '학업 계획 추가' : '할 일 추가',
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}



class CalendarPage extends StatefulWidget {
  final Map<String, bool> completionHistory;

  const CalendarPage({super.key, required this.completionHistory});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime _focusedMonth = DateTime.now();

  void _goToPreviousMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1);
    });
  }

  void _goToNextMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final firstDayOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final daysInMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final startWeekday = firstDayOfMonth.weekday;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5F2),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Row(
          children: [
            const Text(
              '계획 달성 현황', 
              style: TextStyle(
                color: Colors.black87, 
                fontWeight: FontWeight.w800, 
                fontSize: 22
              ),
            ),
          ],
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children:[
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: _goToPreviousMonth,
                ),
                Text('${_focusedMonth.year}년 ${_focusedMonth.month}월', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black87, fontSize: 18)),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: _goToNextMonth,
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: ['일', '월', '화', '수', '목', '금', '토'].map((day) {
                return Text(
                  day,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black54),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.7,
                ),
                itemCount: startWeekday % 7 + daysInMonth,
                itemBuilder: (context, index) {
                  final dayNumber = index - (startWeekday % 7) + 1;
                  if (dayNumber < 1) return const SizedBox();

                  final key = '${_focusedMonth.year}-${_focusedMonth.month}-$dayNumber';
                  final isCompleted = widget.completionHistory[key] == true;

                  return Container(
                    decoration: BoxDecoration(
                      color: isCompleted ? const Color(0xFFFFD23F) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.black, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$dayNumber',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isCompleted ? Colors.black : Colors.black45,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}



class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key});

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  Map<String, Map<String, dynamic>> _timetable = {};

  final List<String> _days = ['월', '화', '수', '목', '금'];
  List<int> _periods = [1, 2, 3, 4, 5, 6, 7];

  bool _isSelectionMode = false;
  Set<String> _selectedKeys = {};

  @override
  void initState() {  
    super.initState();
    _loadTimetable();
    _loadPeriodCount();
  }

  void _addPeriod() {  //교시 추가
    if (_periods.length >= 12) return;
    setState(() {
      _periods.add(_periods.length + 1);
    });
    _savePeriodCount();
  }

  void _removePeriod() {  //교시 삭제
    if (_periods.length <= 1) return;
    final lastPeriod = _periods.last;
    setState(() {
      _periods.removeLast();
    });
    for (final day in _days) {
      _timetable.remove('$day-$lastPeriod');
    }
    _saveTimetable();
    _savePeriodCount();
  }

  Future<void> _loadTimetable() async {  
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('timetable');
    if (saved != null) {
      final Map<String, dynamic> decoded = jsonDecode(saved);
      setState(() {
        _timetable = decoded.map(
          (key, value) => MapEntry(key, Map<String, dynamic>.from(value as Map)),
        );
      });
    }
  }

  Future<void> _saveTimetable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('timetable', jsonEncode(_timetable));
  }

  Future<void> _savePeriodCount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('periodCount', _periods.length);
  }

  Future<void> _loadPeriodCount() async {
    final prefs = await SharedPreferences.getInstance();
    final count = prefs.getInt('periodCount') ?? 7;
    setState(() {
      _periods = List.generate(count, (index) => index + 1);
    });
  }

  List<String> _getUsedSubjects() {
    final subjects = _timetable.values.map((v) => v['subject'] as String).toSet().toList();
    subjects.sort();
    return subjects;
  }

  Color? _findColorForSubject(String subject) {
    if (subject.isEmpty) return null;
    for (final v in _timetable.values) {
      if (v['subject'] == subject) {
        return Color(v['color'] as int);
      }
    }
    return null;
  }

  void _startSelectionMode() {
    setState(() {
      _isSelectionMode = true;
      _selectedKeys = {};
    });
  }

  void _cancelSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedKeys = {};
    });
  }

  void _toggleSelection(String key) {
    setState(() {
      if (_selectedKeys.contains(key)) {
        _selectedKeys.remove(key);
      } else {
        _selectedKeys.add(key);
      }
    });
  }

  Widget _buildColorSwatch({
    required Color color,
    required bool isMatched,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: isMatched ? const Color(0xFFE53E5C) : Colors.black,
            width: isMatched ? 3 : 1.5,
          ),
        ),
        child: isMatched
            ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFFE53E5C))
            : null,
      ),
    );
  }

  Widget _buildExistingSubjectChips({
    required TextEditingController controller,
    required void Function(void Function()) setDialogState,
    required void Function(Color) onColorPicked,
  }) {
    final usedSubjects = _getUsedSubjects();
    if (usedSubjects.isEmpty) return const SizedBox();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('기존 과목에서 채우기',
            style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: usedSubjects.map((subject) {
            final colorValue =
                _timetable.values.firstWhere((v) => v['subject'] == subject)['color'] as int;
            return GestureDetector(
              onTap: () => setDialogState(() {
                controller.text = subject;
                onColorPicked(Color(colorValue));
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Color(colorValue),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
                child: Text(subject, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> _showBulkAssignDialog() async {
    if (_selectedKeys.isEmpty) return;

    final controller = TextEditingController();
    Color selectedColor = timetableColors[0];
    bool showExtraColors = false;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final matchedColor = _findColorForSubject(controller.text.trim());
            final effectiveColor = matchedColor ?? selectedColor;

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Colors.black, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('선택한 ${_selectedKeys.length}칸에 적용',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 16),
                      _buildExistingSubjectChips(
                        controller: controller,
                        setDialogState: setDialogState,
                        onColorPicked: (c) => selectedColor = c,
                      ),
                      const Text('과목명', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: controller,
                        autofocus: true,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          hintText: '예: 수학, 영어, 화학...',
                          filled: true,
                          fillColor: const Color(0xFFF7F5F2),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Colors.black, width: 1.5),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Colors.black, width: 2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('색상', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          ...timetableColors.map((color) {
                            return _buildColorSwatch(
                              color: color,
                              isMatched: color.toARGB32() == effectiveColor.toARGB32(),
                              onTap: () => setDialogState(() => selectedColor = color),
                            );
                          }),
                          if (!showExtraColors)
                            GestureDetector(
                              onTap: () => setDialogState(() => showExtraColors = true),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: const Color.fromARGB(53, 211, 211, 211),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.black, width: 1.5),
                                ),
                                child: const Icon(Icons.add_rounded, size: 18, color: Colors.black87),
                              ),
                            ),
                          if (showExtraColors)
                            ...timetableExtraColors.map((color) {
                              return _buildColorSwatch(
                                color: color,
                                isMatched: color.toARGB32() == effectiveColor.toARGB32(),
                                onTap: () => setDialogState(() => selectedColor = color),
                              );
                            }),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(context, null),
                              child: const Text('취소',
                                  style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                final subject = controller.text.trim();
                                if (subject.isEmpty) return;
                                Navigator.pop(context, {
                                  'subject': subject,
                                  'color': effectiveColor.toARGB32(),
                                });
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE53E5C),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: const BorderSide(color: Colors.black, width: 1.5),
                                ),
                              ),
                              child: const Text('적용', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (result == null) return;

    setState(() {
      for (final key in _selectedKeys) {
        _timetable[key] = result;
      }
      _selectedKeys.clear();
      _isSelectionMode = false;
    });
    _saveTimetable();
  }

  Future<void> _showEditDialog(String key) async {
    final existing = _timetable[key];
    if (existing == null) return;

    final controller = TextEditingController(text: existing['subject'] as String);
    Color selectedColor = Color(existing['color'] as int);
    bool showExtraColors =
        timetableExtraColors.any((c) => c.toARGB32() == selectedColor.toARGB32());

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final matchedColor = _findColorForSubject(controller.text.trim());
            final effectiveColor = matchedColor ?? selectedColor;

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Colors.black, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$key교시 수정', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 16),
                      _buildExistingSubjectChips(
                        controller: controller,
                        setDialogState: setDialogState,
                        onColorPicked: (c) => selectedColor = c,
                      ),
                      TextField(
                        controller: controller,
                        autofocus: true,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFF7F5F2),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Colors.black, width: 1.5),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Colors.black, width: 2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...timetableColors.map((color) {
                            return _buildColorSwatch(
                              color: color,
                              isMatched: color.toARGB32() == effectiveColor.toARGB32(),
                              onTap: () => setDialogState(() => selectedColor = color),
                            );
                          }),
                          if (!showExtraColors)
                            GestureDetector(
                              onTap: () => setDialogState(() => showExtraColors = true),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.black, width: 1.5),
                                ),
                                child: const Icon(Icons.add_rounded, size: 18, color: Colors.black87),
                              ),
                            ),
                          if (showExtraColors)
                            ...timetableExtraColors.map((color) {
                              return _buildColorSwatch(
                                color: color,
                                isMatched: color.toARGB32() == effectiveColor.toARGB32(),
                                onTap: () => setDialogState(() => selectedColor = color),
                              );
                            }),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(context, {'subject': '', 'color': 0}),
                              child: const Text('삭제',
                                  style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(context, null),
                              child: const Text('취소',
                                  style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => Navigator.pop(context, {
                                'subject': controller.text.trim(),
                                'color': effectiveColor.toARGB32(),
                              }),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE53E5C),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: const BorderSide(color: Colors.black, width: 1.5),
                                ),
                              ),
                              child: const Text('저장', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (result == null) return;

    setState(() {
      final subject = result['subject'] as String;
      if (subject.isEmpty) {
        _timetable.remove(key);
      } else {
        _timetable[key] = result;
      }
    });
    _saveTimetable();
  }

  Future<void> _clearAllTimetable() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Colors.black, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('시간표를 전체 삭제합니다',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('되돌릴 수 없습니다',
                  style: TextStyle(color: Colors.black45, fontSize: 13)),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('취소',
                          style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE53E5C),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: Colors.black, width: 1.5),
                        ),
                      ),
                      child: const Text('삭제', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true) {
      setState(() {
        _timetable.clear();
      });
      _saveTimetable();
    }
  }

  void _onCellTap(String key) {
    if (_isSelectionMode) {
      _toggleSelection(key);
    } else {
      final existing = _timetable[key];
      if (existing == null) {
        _startSelectionMode();
        _toggleSelection(key);
      } else {
        _showEditDialog(key);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('시간표',
            style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w800, fontSize: 22)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            if (_isSelectionMode)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFBEE3F8),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
                child: Text(
                  '적용할 칸을 선택하세요 (${_selectedKeys.length}개 선택됨)',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.black, width: 2),
              ),
              child: Column(
                children: [
                  _buildHeaderRow(),
                  const SizedBox(height: 4),
                  for (final period in _periods) _buildPeriodRow(period),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (_isSelectionMode)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _selectedKeys.isEmpty ? null : _showBulkAssignDialog,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53E5C),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Colors.black, width: 2),
                    ),
                  ),
                  child: Text('선택 완료 (${_selectedKeys.length})',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _addPeriod,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('교시 추가', style: TextStyle(fontWeight: FontWeight.w800)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFBEE3F8),
                          foregroundColor: Colors.black87,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: Colors.black, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _removePeriod,
                        icon: const Icon(Icons.remove_rounded),
                        label: const Text('교시 삭제', style: TextStyle(fontWeight: FontWeight.w800)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFED7D7),
                          foregroundColor: Colors.black87,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: Colors.black, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            if (!_isSelectionMode)
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _startSelectionMode,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('시간표 추가', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 222, 239, 153),
                    foregroundColor: Colors.black87,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _cancelSelectionMode,
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('선택 취소', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFED7D7),
                    foregroundColor: Colors.black87,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                ),
              ),
            if (!_isSelectionMode) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton.icon(
                  onPressed: _clearAllTimetable,
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.black45),
                  label: const Text('시간표 전체 삭제',
                      style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderRow() {
    return Row(
      children: [
        _buildCell(width: 32, child: const SizedBox()),
        for (final day in _days)
          _buildCell(
            child: Text(
              day,
              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.black87),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _buildPeriodRow(int period) {
    return Row(
      children: [
        _buildCell(
          width: 32,
          child: Text('$period',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.black54)),
        ),
        for (final day in _days) _buildSubjectCell(day, period),
      ],
    );
  }

  Widget _buildSubjectCell(String day, int period) {
    final key = '$day-$period';
    final data = _timetable[key];
    final subject = data?['subject'] as String?;
    final hasSubject = subject != null && subject.isNotEmpty;
    final isSelected = _selectedKeys.contains(key);
    final cellColor = hasSubject ? Color(data!['color'] as int) : const Color(0xFFF7F5F2);

    return Expanded(
      child: GestureDetector(
        onTap: () => _onCellTap(key),
        child: Container(
          height: 52,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: cellColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFE53E5C)
                  : (hasSubject ? Colors.black : Colors.black26),
              width: isSelected ? 2.5 : (hasSubject ? 1.5 : 1),
            ),
          ),
          alignment: Alignment.center,
          child: isSelected
              ? const Icon(Icons.check_rounded, color: Color(0xFFE53E5C), size: 20)
              : Text(
                  subject ?? '',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black87),
                  textAlign: TextAlign.center,
                ),
        ),
      ),
    );
  }

  Widget _buildCell({double? width, required Widget child}) {
    if (width != null) {
      return SizedBox(width: width, height: 32, child: Center(child: child));
    }
    return Expanded(child: SizedBox(height: 32, child: Center(child: child)));
  }
}