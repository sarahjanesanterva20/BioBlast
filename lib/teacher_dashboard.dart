import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_sync.dart';
import 'hub.dart' show sessionTitle;
import 'student_account.dart';
import 'teacher_login.dart';

/// One student's learning snapshot. Data comes from the existing local
/// StudentAccount profiles or the authenticated BioBlast teacher endpoint.
/// No example student records are inserted.
class TeacherStudentSnapshot {
  final String id;
  final String name;
  final List<int> stepsPerLesson;
  final List<bool> completed;
  final List<String?> scores;
  final String? lastUpdated;

  const TeacherStudentSnapshot({
    required this.id,
    required this.name,
    required this.stepsPerLesson,
    required this.completed,
    required this.scores,
    this.lastUpdated,
  });

  int get completedLessons => completed.where((value) => value).length;
  int get completedSteps => stepsPerLesson.fold(0, (sum, value) => sum + value);
  double get completion => completedLessons / 8;
  bool get hasProgress => completedSteps > 0 || completedLessons > 0;

  /// A lesson is completed when its Play step is marked complete, consistent
  /// with the original BioBlast progress rules.
  String lessonStatus(int index) {
    if (completed[index]) return 'Completed';
    if (stepsPerLesson[index] > 0) return 'In Progress';
    return 'Not Started';
  }

  static TeacherStudentSnapshot fromServer(Map<String, dynamic> data) {
    final rawLessons = data['lessons'] as List<dynamic>? ?? const [];
    final byNumber = <int, Map<String, dynamic>>{};

    for (final raw in rawLessons) {
      if (raw is! Map) continue;
      final lesson = Map<String, dynamic>.from(raw);
      final number = lesson['number'];
      if (number is int && number >= 1 && number <= 8) {
        byNumber[number] = lesson;
      }
    }

    final steps = <int>[];
    final completed = <bool>[];
    final scores = <String?>[];

    for (var n = 1; n <= 8; n++) {
      final lesson = byNumber[n] ?? const <String, dynamic>{};
      final fields = lesson['steps'] is Map
          ? Map<String, dynamic>.from(lesson['steps'] as Map)
          : const <String, dynamic>{};
      steps.add(
        ['learn', 'explore', 'sim', 'play']
            .where((key) => fields[key] == true)
            .length,
      );
      completed.add(fields['play'] == true);
      final correct = lesson['scoreCorrect'];
      final total = lesson['scoreTotal'];
      scores.add(correct is int && total is int && total > 0
          ? '$correct / $total (${(correct * 100 / total).round()}%)'
          : null);
    }

    return TeacherStudentSnapshot(
      id: (data['id'] ?? '').toString(),
      name: (data['name'] ?? 'Student').toString(),
      stepsPerLesson: steps,
      completed: completed,
      scores: scores,
      lastUpdated: (data['changedAt'] ?? data['receivedAt'])?.toString(),
    );
  }

  /// Offline teacher preview: only profiles saved on THIS device.
  static Future<List<TeacherStudentSnapshot>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final profiles = await StudentAccount.profiles();
    final result = <TeacherStudentSnapshot>[];

    for (final profile in profiles) {
      final id = profile['id'] ?? '';
      if (id.isEmpty) continue;

      bool stepDone(int session, String step) =>
          prefs.getBool('student_${id}_f_s${session}_$step') ?? false;

      final steps = <int>[];
      final completed = <bool>[];
      final scores = <String?>[];

      for (var session = 1; session <= 8; session++) {
        steps.add(
          ['learn', 'explore', 'sim', 'play']
              .where((step) => stepDone(session, step))
              .length,
        );
        completed.add(stepDone(session, 'play'));

        final correct =
        prefs.getInt('student_${id}_score_s${session}_correct');
        final total = prefs.getInt('student_${id}_score_s${session}_total');
        scores.add(correct != null && total != null && total > 0
            ? '$correct / $total (${(correct * 100 / total).round()}%)'
            : null);
      }

      result.add(
        TeacherStudentSnapshot(
          id: id,
          name: profile['fullName'] ?? 'Student',
          stepsPerLesson: steps,
          completed: completed,
          scores: scores,
          lastUpdated: prefs.getString('student_${id}_last_updated'),
        ),
      );
    }

    result.sort((a, b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }
}

class TeacherDashboardScreen extends StatefulWidget {
  const TeacherDashboardScreen({super.key});

  @override
  State<TeacherDashboardScreen> createState() =>
      _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
  static const Color _navy = Color(0xFF06142D);
  static const Color _panel = Color(0xFF0B2345);
  static const Color _blue = Color(0xFF249BFF);
  static const Color _green = Color(0xFF39E75F);
  static const Color _orange = Color(0xFFFFA326);
  static const Color _muted = Color(0xFF9CB1CC);

  List<TeacherStudentSnapshot> students = [];
  bool loading = true;
  String search = '';
  String? loadError;
  String? selectedStudentId;
  String selectedPage = 'Dashboard';

  final TextEditingController _searchController = TextEditingController();

  TeacherStudentSnapshot? get selectedStudent {
    if (students.isEmpty) return null;
    for (final student in students) {
      if (student.id == selectedStudentId) return student;
    }
    return students.first;
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      loading = true;
      loadError = null;
    });

    try {
      List<TeacherStudentSnapshot> list;
      if (TeacherPrototypeAuth.onlineMode) {
        final raw = await CloudSync.teacherStudents();
        list = raw
            .whereType<Map>()
            .map((record) => TeacherStudentSnapshot.fromServer(
          Map<String, dynamic>.from(record),
        ))
            .toList();
        list.sort((a, b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      } else {
        list = await TeacherStudentSnapshot.loadAll();
      }

      if (!mounted) return;
      setState(() {
        students = list;
        if (!list.any((student) => student.id == selectedStudentId)) {
          selectedStudentId = list.isEmpty ? null : list.first.id;
        }
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = error.toString();
      });
    }
  }

  Future<void> _signOut() async {
    if (TeacherPrototypeAuth.onlineMode) {
      await CloudSync.teacherSignOut();
    }
    TeacherPrototypeAuth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const TeacherLoginScreen()),
          (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!TeacherPrototypeAuth.signedIn) {
      return const TeacherLoginScreen();
    }

    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Scaffold(
      backgroundColor: _navy,
      appBar: wide
          ? null
          : AppBar(
        backgroundColor: _navy,
        title: const Text('BioBlast • Teacher'),
        actions: [
          IconButton(
            tooltip: 'Refresh student records',
            onPressed: loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      drawer: wide
          ? null
          : Drawer(
        backgroundColor: _navy,
        child: SafeArea(child: _sidebar()),
      ),
      body: SafeArea(
        child: wide
            ? Row(
          children: [
            SizedBox(width: 250, child: _sidebar()),
            Expanded(child: _mainContent()),
          ],
        )
            : _mainContent(),
      ),
    );
  }

  Widget _sidebar() {
    const items = <(String, IconData)>[
      ('Dashboard', Icons.dashboard_rounded),
      ('Students', Icons.groups_rounded),
      ('Sessions', Icons.menu_book_rounded),
      ('Progress', Icons.bar_chart_rounded),
      ('Reports', Icons.description_rounded),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 20),
      decoration: const BoxDecoration(
        color: _navy,
        border: Border(right: BorderSide(color: _blue, width: 0.8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.biotech_rounded, size: 65, color: _green),
          const SizedBox(height: 4),
          const Text(
            'BioBLAST',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 31,
              fontWeight: FontWeight.w900,
              color: _green,
            ),
          ),
          const Text(
            'Explore • Learn • Play',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 34),
          ...items.map(
                (item) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _navigationItem(item.$1, item.$2),
            ),
          ),
          const Spacer(),
          const Icon(Icons.eco_outlined, color: _green, size: 60),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _navigationItem(String title, IconData icon) {
    final active = selectedPage == title;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        setState(() => selectedPage = title);
        if (MediaQuery.sizeOf(context).width < 1000) {
          Navigator.of(context).pop();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: active ? _green.withValues(alpha: 0.17) : _panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? _green : _blue),
        ),
        child: Row(
          children: [
            Icon(icon, color: active ? _green : Colors.white70),
            const SizedBox(width: 13),
            Text(
              title,
              style: TextStyle(
                color: active ? _green : Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mainContent() {
    final filtered = students
        .where((student) =>
        student.name.toLowerCase().contains(search.toLowerCase()))
        .toList();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _header(),
          const SizedBox(height: 18),
          if (loadError != null) ...[
            _notice(
              'Cannot load student records: $loadError',
              color: _orange,
            ),
            TextButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
            const SizedBox(height: 12),
          ],
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: _green)),
            )
          else ...[
            _summaryCards(),
            const SizedBox(height: 20),
            if (selectedPage == 'Reports')
              _reportsPage()
            else if (selectedPage == 'Sessions')
              _sessionsOverview()
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final list = _studentList(filtered);
                  final details = _studentDetails(selectedStudent);
                  if (constraints.maxWidth >= 760) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: list),
                        const SizedBox(width: 16),
                        Expanded(flex: 7, child: details),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      list,
                      const SizedBox(height: 16),
                      details,
                    ],
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _header() {
    final title = selectedPage == 'Dashboard'
        ? 'Teacher Dashboard'
        : selectedPage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 30,
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh student records',
              onPressed: loading ? null : _refresh,
              icon: const Icon(Icons.refresh_rounded, color: _blue),
            ),
          ],
        ),
        const SizedBox(height: 5),
        const Text(
          'Monitor each student’s lessons, scores, and progress in BioBlast.',
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 9),
        Text(
          TeacherPrototypeAuth.onlineMode
              ? 'Online records: updated when students join the class and sync.'
              : 'Local preview: shows profiles stored on this device only.',
          style: const TextStyle(color: _orange, fontSize: 12),
        ),
      ],
    );
  }

  Widget _summaryCards() {
    final total = students.length;
    final finished =
    students.fold<int>(0, (sum, s) => sum + s.completedLessons);
    final average = total == 0 ? 0 : (finished * 100 / (total * 8)).round();
    final withProgress = students.where((s) => s.hasProgress).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 970
            ? 4
            : constraints.maxWidth >= 490
            ? 2
            : 1;
        const gap = 12.0;
        final width = (constraints.maxWidth - gap * (cols - 1)) / cols;

        final cards = [
          _statCard('Total Students', '$total', Icons.groups_rounded, _blue),
          _statCard(
            'Students With Progress',
            '$withProgress',
            Icons.fact_check_outlined,
            _green,
          ),
          _statCard(
            'Average Completion',
            '$average%',
            Icons.bar_chart_rounded,
            _orange,
          ),
          _statCard(
            'Completed Sessions',
            '$finished',
            Icons.check_circle_outline,
            _blue,
          ),
        ];
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards.map((card) => SizedBox(width: width, child: card))
              .toList(),
        );
      },
    );
  }

  Widget _statCard(
      String label, String value, IconData icon, Color accent) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent, width: 1.6),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: accent.withValues(alpha: 0.20),
            child: Icon(icon, color: accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 26,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _studentList(List<TeacherStudentSnapshot> filtered) {
    return _panelBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Student List',
            style: TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 13),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => search = value),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search student...',
              hintStyle: const TextStyle(color: _muted),
              prefixIcon: const Icon(Icons.search, color: _blue),
              filled: true,
              fillColor: _navy,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 13),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                students.isEmpty
                    ? (TeacherPrototypeAuth.onlineMode
                    ? 'No synced students yet. Students must enroll and sync.'
                    : 'No student profiles saved on this device.')
                    : 'No matching students.',
                style: const TextStyle(color: _muted),
              ),
            ),
          ...filtered.map(_studentTile),
        ],
      ),
    );
  }

  Widget _studentTile(TeacherStudentSnapshot student) {
    final selected = selectedStudent?.id == student.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => setState(() => selectedStudentId = student.id),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? _green.withValues(alpha: 0.12) : _navy,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? _green : _blue.withValues(alpha: 0.7),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: _blue,
                child: Icon(Icons.person, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${student.completedLessons} of 8 sessions completed',
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                    const SizedBox(height: 7),
                    LinearProgressIndicator(
                      value: student.completion,
                      minHeight: 7,
                      backgroundColor: Colors.white24,
                      valueColor: const AlwaysStoppedAnimation<Color>(_green),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${(student.completion * 100).round()}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _studentDetails(TeacherStudentSnapshot? student) {
    if (student == null) {
      return _panelBox(
        child: const Text(
          'Select a student to view individual lesson progress.',
          style: TextStyle(color: _muted),
        ),
      );
    }

    return _panelBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 27,
                backgroundColor: _blue,
                child: Icon(Icons.person, color: Colors.white, size: 32),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  student.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${(student.completion * 100).round()}%',
                    style: const TextStyle(
                      color: _green,
                      fontWeight: FontWeight.bold,
                      fontSize: 26,
                    ),
                  ),
                  const Text(
                    'Completed',
                    style: TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 15),
          LinearProgressIndicator(
            value: student.completion,
            minHeight: 10,
            backgroundColor: Colors.white24,
            valueColor: const AlwaysStoppedAnimation<Color>(_green),
          ),
          const SizedBox(height: 9),
          Text(
            '${student.completedLessons} of 8 lessons completed • '
                '${student.completedSteps} of 32 learning steps completed',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 24),
          const Text(
            'Learning Sessions (1–8)',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final children = List.generate(
                8,
                    (index) => _lessonTile(student, index),
              );
              if (constraints.maxWidth >= 550) {
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: children
                      .map((child) => SizedBox(
                    width: (constraints.maxWidth - 10) / 2,
                    child: child,
                  ))
                      .toList(),
                );
              }
              return Column(
                children: children
                    .map((child) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: child,
                ))
                    .toList(),
              );
            },
          ),
          if (student.lastUpdated != null &&
              student.lastUpdated!.trim().isNotEmpty) ...[
            const SizedBox(height: 17),
            Text(
              'Last ${TeacherPrototypeAuth.onlineMode ? 'reported update' : 'local update'}: '
                  '${student.lastUpdated}',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ],
          const SizedBox(height: 14),
          _notice(
            'Session status and scores are based on the selected student’s '
                'saved learning steps. Points, levels, and recent activity are '
                'not shown because they are not supplied by the current teacher data API.',
            color: _muted,
          ),
        ],
      ),
    );
  }

  Widget _lessonTile(TeacherStudentSnapshot student, int index) {
    final status = student.lessonStatus(index);
    final accent = status == 'Completed'
        ? _green
        : status == 'In Progress'
        ? _orange
        : _muted;
    final symbol = status == 'Completed'
        ? Icons.check_circle
        : status == 'In Progress'
        ? Icons.play_circle_fill
        : Icons.radio_button_unchecked;

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: _navy,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(symbol, color: accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Session ${index + 1}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                status,
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            sessionTitle(index + 1),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 5),
          Text(
            '${student.stepsPerLesson[index]}/4 steps completed',
            style: const TextStyle(color: _muted, fontSize: 11),
          ),
          if (student.scores[index] != null) ...[
            const SizedBox(height: 3),
            Text(
              'Game score: ${student.scores[index]}',
              style: const TextStyle(color: _blue, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sessionsOverview() {
    return _panelBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Class Session Completion',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          for (var i = 0; i < 8; i++) ...[
            Text(
              'Session ${i + 1}: ${sessionTitle(i + 1)}',
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: students.isEmpty
                  ? 0
                  : students.where((s) => s.completed[i]).length /
                  students.length,
              minHeight: 8,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(_green),
            ),
            const SizedBox(height: 5),
            Text(
              '${students.where((s) => s.completed[i]).length}'
                  ' / ${students.length} students completed',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
            const SizedBox(height: 15),
          ],
        ],
      ),
    );
  }

  Widget _reportsPage() {
    final finished =
    students.fold<int>(0, (sum, s) => sum + s.completedLessons);
    return _panelBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Class Summary Report',
            style: TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          Text(
            'Students: ${students.length}',
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            'Completed sessions: $finished of ${students.length * 8}',
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            'Completion rate: ${students.isEmpty ? 0 : (finished * 100 / (students.length * 8)).round()}%',
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 15),
          const Text(
            'This is an on-screen summary of available student records, '
                'not an exported file or a survey result.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _notice(String message, {required Color color}) {
    return Text(message, style: TextStyle(color: color, fontSize: 12));
  }

  Widget _panelBox({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _blue, width: 1.2),
      ),
      child: child,
    );
  }
}
