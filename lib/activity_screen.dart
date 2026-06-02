import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:table_calendar/table_calendar.dart';
import 'widgets/base_scaffold.dart';

class ActivityScreen extends StatefulWidget {
  final String? userId; // For Admin view
  final bool isAdmin;
  final bool isEmbedded;

  const ActivityScreen({
    super.key,
    this.userId,
    this.isAdmin = false,
    this.isEmbedded = false,
  });

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const bg = Color(0xFF0B0616);
  static const accent = Color(0xFF8B5CF6);
  static const successColor = Color(0xFF00FF00); // Neon Green
  static const failedColor = Color(0xFFFF4C6A); // Subtle Red
  static const pendingColor = Colors.grey;

  late CalendarFormat _calendarFormat;
  late DateTime _focusedDay;
  DateTime? _selectedDay;

  Map<DateTime, Map<String, dynamic>> _historyData = {};
  List<Map<String, dynamic>> _selectedDayQuests = [];
  bool _isLoading = true;

  // ── Filter State ──────────────────────────────────────────────────────────
  String? _selectedQuestFilter;
  List<String> _uniqueQuestTypes = [];

  @override
  void initState() {
    super.initState();
    _calendarFormat = CalendarFormat.month;
    _focusedDay = DateTime.now();
    // Normalize initial selected day
    _selectedDay = DateTime(_focusedDay.year, _focusedDay.month, _focusedDay.day);
    _fetchHistory();
  }

  String get _uid =>
      widget.userId ?? FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<void> _fetchHistory() async {
    if (_uid.isEmpty) return;

    setState(() => _isLoading = true);
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(_uid)
          .collection('history')
          .get();

      final Map<DateTime, Map<String, dynamic>> tempData = {};
      final Set<String> types = {};

      for (var doc in snap.docs) {
        final data = doc.data();
        final timestamp = data['date'] as Timestamp?;
        if (timestamp == null) continue;
        
        final date = timestamp.toDate();
        final normalizedDate = DateTime(date.year, date.month, date.day);
        tempData[normalizedDate] = data;

        final quests = data['quests'] as Map<String, dynamic>? ?? {};
        for (var q in quests.values) {
          if (q['type'] != null) {
            types.add(q['type'] as String);
          } else {
            // retro-compatibility if type is missing
            types.add('FOCUS');
          }
        }
      }

      setState(() {
        _historyData = tempData;
        _uniqueQuestTypes = types.toList()..sort();
        _isLoading = false;
      });
      _onDaySelected(_selectedDay!, _focusedDay);
    } catch (e) {
      debugPrint('History Error: $e');
      setState(() => _isLoading = false);
    }
  }

  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) async {
    // Normalize selectedDay to midnight local time for consistent map lookups
    final normalized = DateTime(selectedDay.year, selectedDay.month, selectedDay.day);
    
    setState(() {
      _selectedDay = normalized;
      _focusedDay = focusedDay;
      _selectedDayQuests = [];
    });

    if (_historyData.containsKey(normalized)) {
      final data = _historyData[normalized]!;
      final questsMap = data['quests'] as Map<String, dynamic>? ?? {};
      setState(() {
        _selectedDayQuests =
            questsMap.values.cast<Map<String, dynamic>>().toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _isLoading
        ? const Center(child: CircularProgressIndicator(color: accent))
        : Column(
            children: [
              if (widget.isAdmin) _buildFilterDropdown(),
              _buildCalendar(),
              const SizedBox(height: 20),
              if (!widget.isEmbedded) Expanded(child: _buildQuestList()),
              if (widget.isEmbedded) _buildQuestList(shrinkWrap: true),
            ],
          );

    if (widget.isEmbedded) return body;

    return BaseScaffold(
      backgroundColor: bg,
      showAiFab: false,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'NEXUS ACTIVITY',
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        centerTitle: true,
      ),
      body: body,
    );
  }

  Widget _buildFilterDropdown() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1230),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _selectedQuestFilter,
          hint: Text(
            'FILTER BY MISSION TYPE',
            style: GoogleFonts.orbitron(color: Colors.white24, fontSize: 10),
          ),
          dropdownColor: const Color(0xFF1A1230),
          isExpanded: true,
          style: GoogleFonts.orbitron(color: Colors.white, fontSize: 12),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                'SHOW ALL CATEGORIES',
                style: GoogleFonts.orbitron(color: accent, fontSize: 10),
              ),
            ),
            ..._uniqueQuestTypes.map(
              (t) => DropdownMenuItem<String?>(value: t, child: Text(t.toUpperCase())),
            ),
          ],
          onChanged: (v) => setState(() => _selectedQuestFilter = v),
        ),
      ),
    );
  }

  Widget _buildCalendar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1230),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: TableCalendar(
        firstDay: DateTime.utc(2023, 1, 1),
        lastDay: DateTime.now().add(const Duration(days: 365)),
        focusedDay: _focusedDay,
        calendarFormat: _calendarFormat,
        selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
        onDaySelected: _onDaySelected,
        startingDayOfWeek: StartingDayOfWeek.monday,
        headerStyle: HeaderStyle(
          formatButtonVisible: false,
          titleCentered: true,
          titleTextStyle: GoogleFonts.orbitron(color: Colors.white, fontSize: 16),
          leftChevronIcon: const Icon(Icons.chevron_left, color: accent),
          rightChevronIcon: const Icon(Icons.chevron_right, color: accent),
        ),
        calendarStyle: CalendarStyle(
          defaultTextStyle: const TextStyle(color: Colors.white70),
          weekendTextStyle: const TextStyle(color: Colors.white38),
          selectedDecoration: const BoxDecoration(
            color: accent,
            shape: BoxShape.circle,
          ),
          todayDecoration: BoxDecoration(
            color: accent.withValues(alpha: 0.3),
            shape: BoxShape.circle,
          ),
        ),
        calendarBuilders: CalendarBuilders(
          markerBuilder: (context, date, events) {
            final normalizedDate = DateTime(date.year, date.month, date.day);
            final data = _historyData[normalizedDate];
            if (data == null) return null;

            Color markerColor = pendingColor;

            if (_selectedQuestFilter != null) {
              // Filter logic for Admin view
              final quests = data['quests'] as Map<String, dynamic>? ?? {};
              final filteredQuestList = quests.values.where((q) {
                final type = q['type'] as String? ?? 'FOCUS';
                return type == _selectedQuestFilter;
              }).toList();

              if (filteredQuestList.isEmpty) return null;

              final hasFailed = filteredQuestList.any((q) => q['status'] == 'failed');
              markerColor = hasFailed ? failedColor : successColor;
            } else {
              // General summary logic
              final failed = (data['failedIds'] as List?)?.length ?? 0;
              final completed = (data['completedIds'] as List?)?.length ?? 0;
              if (failed > 0) {
                markerColor = failedColor;
              } else if (completed > 0) {
                markerColor = successColor;
              }
            }

            return Positioned(
              bottom: 4,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: markerColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: markerColor.withValues(alpha: 0.5),
                      blurRadius: 4,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuestList({bool shrinkWrap = false}) {
    List<Map<String, dynamic>> filteredQuests = _selectedDayQuests;
    if (_selectedQuestFilter != null) {
      filteredQuests =
          _selectedDayQuests.where((q) {
            final type = q['type'] as String? ?? 'FOCUS';
            return type == _selectedQuestFilter;
          }).toList();
    }

    if (filteredQuests.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Text(
            'NO MISSION DATA FOUND',
            style: GoogleFonts.orbitron(color: Colors.white24, fontSize: 10),
          ),
        ),
      );
    }

    final listView = ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: filteredQuests.length,
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
      itemBuilder: (context, index) {
        final q = filteredQuests[index];
        final status = q['status'] as String? ?? 'pending';
        final isSuccess = status == 'completed';
        final color = isSuccess ? successColor : failedColor;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1230),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color.withValues(alpha: 0.1),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q['title']?.toUpperCase() ?? 'UNNAMED MISSION',
                      style: GoogleFonts.orbitron(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          status.toUpperCase(),
                          style: TextStyle(
                            color: color.withValues(alpha: 0.7),
                            fontSize: 10,
                            letterSpacing: 1,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '•',
                          style: TextStyle(color: Colors.white24, fontSize: 10),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          (q['type'] as String? ?? 'FOCUS').toUpperCase(),
                          style: TextStyle(
                            color: accent.withValues(alpha: 0.7),
                            fontSize: 10,
                            letterSpacing: 1,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isSuccess)
                Text(
                  '+${q['xp']} XP',
                  style: GoogleFonts.orbitron(
                    color: successColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
        );
      },
    );

    return listView;
  }
}
