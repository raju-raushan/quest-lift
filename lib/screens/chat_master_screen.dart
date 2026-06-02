// lib/screens/chat_master_screen.dart
import 'dart:convert';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shimmer/shimmer.dart';
import 'package:quest_lift/screens/chat_history_screen.dart';
import 'package:quest_lift/services/ai_service.dart';
import 'package:quest_lift/services/drive_service.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class ChatMasterScreen extends StatefulWidget {
  final AIService aiService;
  /// If null, a brand-new session is created when the first message is sent.
  final String? sessionId;
  /// Display title shown in AppBar when resuming a session. Defaults to the
  /// first user message or "New Session".
  final String? sessionTitle;

  const ChatMasterScreen({
    super.key,
    required this.aiService,
    this.sessionId,
    this.sessionTitle,
  });

  @override
  State<ChatMasterScreen> createState() => _ChatMasterScreenState();
}

class _ChatMasterScreenState extends State<ChatMasterScreen> {
  static const _accent = Color(0xFF8B5CF6);
  static const _pink = Color(0xFFD946EF);
  static const _bg = Color(0xFF0A000F);

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isTyping = false;
  List<Map<String, dynamic>>? _extractedTasks;

  // ── Session management ─────────────────────────────────────────────────
  late String _sessionId;
  bool _sessionMetaSaved = false;
  String _sessionTitle = 'New Session';

  // YouTube suggestion state
  bool _awaitingVideoConfirm = false;
  String? _pendingYoutubeQuery;

  @override
  void initState() {
    super.initState();
    // Use provided sessionId or generate a fresh one from the current milliseconds
    _sessionId = widget.sessionId ??
        DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
            UniqueKey().hashCode.abs().toRadixString(36);
    _sessionTitle = widget.sessionTitle ?? 'New Session';
    _initChat();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initChat() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    if (!widget.aiService.isPersonalized) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists && mounted) {
        final data = doc.data();
        widget.aiService.updateUserContext(
          codename: data?['codename'],
          playerClass: data?['playerClass'],
        );
      }
    }

    if (mounted && _messages.isEmpty) {
      await _loadChatHistory();
      if (_messages.isEmpty && mounted) {
        setState(() {
          _messages.add(
            const _ChatMessage(
              text:
                  "Yo! I'm your Roadmap Architect. ⚒️\n\nBatao sweetheart, kya goal hai aaj ka? Flutter seekhna hai ya world dominate karna hai? Just let me know!",
              isUser: false,
            ),
          );
        });
      }
    }
  }

  Future<void> _loadChatHistory() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Load from the session-specific sub-collection
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('chat_sessions')
        .doc(_sessionId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .limit(100)
        .get();

    if (mounted && snap.docs.isNotEmpty) {
      setState(() {
        _messages.addAll(snap.docs.map((doc) {
          final data = doc.data();
          return _ChatMessage(
            text: data['text'] ?? '',
            isUser: data['isUser'] ?? false,
            youtubeUrl: data['youtubeUrl'],
          );
        }));
      });
      _scrollToBottom();
    }
  }

  /// Saves a single message under the current session.
  /// On the very first user message, also writes (or updates) the session
  /// metadata doc so the History screen can list this session.
  void _saveMessage(String text, bool isUser, {String? youtubeUrl}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final sessionRef = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('chat_sessions')
        .doc(_sessionId);

    // On the first user message, save session metadata
    if (isUser && !_sessionMetaSaved) {
      _sessionMetaSaved = true;
      _sessionTitle = text.length > 60 ? '${text.substring(0, 60)}…' : text;
      await sessionRef.set({
        'title': _sessionTitle,
        'sessionId': _sessionId,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'messageCount': FieldValue.increment(1),
      }, SetOptions(merge: true));
      if (mounted) setState(() {});
    } else if (_sessionMetaSaved) {
      // Keep updatedAt fresh and increment count
      sessionRef.update({
        'updatedAt': FieldValue.serverTimestamp(),
        'messageCount': FieldValue.increment(1),
      }).catchError((_) {});
    }

    await sessionRef.collection('messages').add({
      'text': text,
      'isUser': isUser,
      'timestamp': FieldValue.serverTimestamp(),
      'youtubeUrl': ?youtubeUrl,
    });
  }

  void _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _isTyping = true;
      _controller.clear();
      // Keep _extractedTasks if we're awaiting approval to ensure the card stays visible
      if (widget.aiService.currentPhase != ConversationPhase.awaitingApproval) {
        _extractedTasks = null;
      }
    });
    _saveMessage(text, true);
    _scrollToBottom();

    // ── YouTube video confirmation flow ───────────────────────────────────
    if (_awaitingVideoConfirm) {
      _awaitingVideoConfirm = false;
      final lower = text.toLowerCase();
      if (lower.contains('yes') ||
          lower.contains('sure') ||
          lower.contains('yeah') ||
          lower.contains('ok')) {
        // Ask Gemini to suggest a YouTube video
        final query = _pendingYoutubeQuery ?? 'study tutorial';
        final ytResponse = await widget.aiService.sendMessage(
          'Suggest one YouTube video URL for: "$query". '
          'Reply with ONLY a valid youtube.com/watch?v= link, nothing else.',
        );
        final ytUrl = _extractYoutubeUrl(ytResponse.text);
        if (mounted) {
          setState(() {
            _isTyping = false;
            if (ytUrl != null) {
              _messages.add(
                _ChatMessage(
                  text: "Here's a study resource for you:",
                  isUser: false,
                  youtubeUrl: ytUrl,
                ),
              );
            } else {
              _messages.add(
                const _ChatMessage(
                  text:
                      "I couldn't find a specific link right now. Try searching on YouTube for your topic!",
                  isUser: false,
                ),
              );
            }
          });
          _scrollToBottom();
        }
      } else {
        // User declined video
        if (mounted) {
          setState(() {
            _isTyping = false;
            _messages.add(
              const _ChatMessage(
                text:
                    "Understood! Focus on the quest at hand. You've got this, Operator!",
                isUser: false,
              ),
            );
          });
          _scrollToBottom();
        }
      }
      return;
    }

    // ── RESET AIM special command ─────────────────────────────────────────
    if (text.toUpperCase() == "RESET AIM") {
      await widget.aiService.resetAimQuests();
      if (mounted) {
        setState(() {
          _messages.add(
            const _ChatMessage(
              text: "System Purge successful. Roadmap cleared.",
              isUser: false,
            ),
          );
          _isTyping = false;
        });
        _scrollToBottom();
      }
      return;
    }

    // ── Normal AI message ─────────────────────────────────────────────────
    final response = await widget.aiService.sendMessage(text);

    // Strip JSON code blocks from displayed text
    String cleanText = response.text
        .replaceAll(RegExp(r'```json\s*[\s\S]*?\s*```', multiLine: true), '')
        .trim();

    if (mounted) {
      setState(() {
        _messages.add(_ChatMessage(text: cleanText, isUser: false));
        _isTyping = false;
        if (response.pendingTasks.isNotEmpty) {
          _extractedTasks = response.pendingTasks;
        }
        if (response.shouldDeployAutomatically) {
          _deploy();
        }
      });
      _saveMessage(cleanText, false);
      _scrollToBottom();

      // ── YouTube suggestion trigger for FOCUS/STUDY tasks ───────────────
      if (response.pendingTasks.isNotEmpty) {
        final hasFocusOrStudy = response.pendingTasks.any((t) {
          final type = (t['type'] as String? ?? '').toUpperCase();
          return type == 'FOCUS' || type == 'STUDY';
        });
        if (hasFocusOrStudy) {
          await Future.delayed(const Duration(milliseconds: 600));
          final aimTitle =
              response.pendingTasks.first['title'] as String? ?? 'your study';
          if (mounted) {
            setState(() {
              _awaitingVideoConfirm = true;
              _pendingYoutubeQuery = aimTitle;
              _messages.add(
                _ChatMessage(
                  text:
                      "📺 I noticed you have Focus/Study quests. Would you like me to suggest a YouTube study resource for **\"$aimTitle\"**? (Yes/No)",
                  isUser: false,
                ),
              );
            });
            _scrollToBottom();
          }
        }
      }
    }
  }

  String? _extractYoutubeUrl(String text) {
    final regex = RegExp(
      r'https?://(www\.)?(youtube\.com/watch\?v=|youtu\.be/)[\w\-]+',
    );
    final match = regex.firstMatch(text);
    return match?.group(0);
  }

  void _deploy() async {
    final tasks = _extractedTasks ?? widget.aiService.pendingTasks;
    if (tasks.isEmpty) return;

    final result = await widget.aiService.deployQuests(tasks: tasks);
    if (mounted && result.success) {
      setState(() {
        _extractedTasks = null; // Clear card after successful deployment
      });
      _triggerBackup(); // ── DRIVE BACKUP TRIGGER ──
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "⚔️ QUESTS DEPLOYED! ${result.taskCount} tasks added to your path.",
          ),
          backgroundColor: _accent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  /// Fetches all system quests and saves them to Drive
  Future<void> _triggerBackup() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('quests')
          .where('isSystemGenerated', isEqualTo: true)
          .get();

      final List<Map<String, dynamic>> history = snap.docs
          .map((d) => d.data())
          .toList();
      final jsonStr = jsonEncode(history);

      await DriveService().uploadChatBackup(jsonStr);
      debugPrint("Drive Backup Sync: Success");
    } catch (e) {
      debugPrint("Drive Backup Sync Error: $e");
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: const Color(0xFF130020),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [_accent, _pink]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.psychology,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "AI Architect",
                    style: GoogleFonts.orbitron(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      fontSize: 12,
                    ),
                  ),
                  if (_sessionMetaSaved || widget.sessionId != null)
                    Text(
                      _sessionTitle,
                      style: GoogleFonts.inter(
                        color: Colors.white38,
                        fontSize: 10,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // ── New Session Button ───────────────────────────
          IconButton(
            tooltip: "New Session",
            icon: const Icon(Icons.add_comment_outlined, color: Colors.white70),
            onPressed: () {
              // Open a fresh ChatMasterScreen with a new AIService instance
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatMasterScreen(aiService: AIService()),
                ),
              );
            },
          ),
          IconButton(
            tooltip: "Session History",
            icon: const Icon(Icons.history, color: Colors.white70),
            onPressed: () async {
              // Fetch from Drive (Recovery)
              final jsonStr = await DriveService().fetchChatBackup();
              if (jsonStr != null) {
                debugPrint("Drive Restore: Data retrieved.");
              }

              if (context.mounted) {
                // ignore: unused_local_variable
                final ignored = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ChatHistoryScreen()),
                );
              }
            },
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_accent.withValues(alpha: 0), _pink, _accent.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // ── Messages list ──────────────────────────────────────────────
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              itemCount: _messages.length,
              itemBuilder: (context, index) => _messages[index],
            ),
          ),

          // ── Roadmap preview card ──────────────────────────────────────
          if (_extractedTasks != null) _buildRoadmapCard(),

          // ── Typing indicator ──────────────────────────────────────────
          if (_isTyping) _buildTypingIndicator(),

          // ── Input bar ────────────────────────────────────────────────
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildRoadmapCard() {
    return Container(
      margin: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxHeight: 300),
      decoration: BoxDecoration(
        color: const Color(0xFF130020),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _accent.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: _accent.withValues(alpha: 0.1),
            blurRadius: 20,
            spreadRadius: 5,
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Column(
            children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [_accent.withValues(alpha: 0.2), Colors.transparent]),
              ),
              child: Row(
                children: [
                  Text(
                    "MISSION TIMELINE",
                    style: GoogleFonts.orbitron(
                      color: _pink,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _pink.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  child: Text(
                    "${_extractedTasks!.length} DAYS",
                    style: GoogleFonts.inter(
                      color: _pink,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _extractedTasks!.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final t = _extractedTasks![index];
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _accent.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                          child: Center(
                            child: Text(
                              "${index + 1}",
                              style: GoogleFonts.orbitron(
                                color: _accent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t['title'] as String? ?? 'Unnamed Quest',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                "${t['duration_min'] ?? 60} mins • ${t['type'] ?? 'FOCUS'}",
                                style: GoogleFonts.inter(
                                  color: Colors.white38,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    gradient: const LinearGradient(colors: [_accent, _pink]),
                  ),
                  child: ElevatedButton(
                    onPressed: _deploy,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: Text(
                      "DEPLOY QUEST 🚀",
                      style: GoogleFonts.orbitron(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(left: 20, bottom: 12),
      child: Shimmer.fromColors(
        baseColor: Colors.white.withValues(alpha: 0.05),
        highlightColor: Colors.white.withValues(alpha: 0.15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1A0830),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DotPulse(),
              const SizedBox(width: 12),
              Text(
                "Architect is sketching your fate...",
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 16 + bottomInset),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0018),
        border: Border(top: BorderSide(color: _accent.withValues(alpha: 0.15))),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              style: const TextStyle(color: Colors.white),
              onSubmitted: (_) => _sendMessage(),
              decoration: InputDecoration(
                hintText: "Talk to Architect...",
                hintStyle: GoogleFonts.inter(color: Colors.white24),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [_accent, _pink],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Message widget ─────────────────────────────────────────────────────────────

class _ChatMessage extends StatefulWidget {
  final String text;
  final bool isUser;
  final String? youtubeUrl;
  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.youtubeUrl,
  });

  @override
  State<_ChatMessage> createState() => _ChatMessageState();
}

class _ChatMessageState extends State<_ChatMessage> {
  YoutubePlayerController? _ytController;

  @override
  void initState() {
    super.initState();
    if (widget.youtubeUrl != null) {
      final videoId = YoutubePlayer.convertUrlToId(widget.youtubeUrl!);
      if (videoId != null) {
        _ytController = YoutubePlayerController(
          initialVideoId: videoId,
          flags: const YoutubePlayerFlags(autoPlay: false, mute: false),
        );
      }
    }
  }

  @override
  void dispose() {
    _ytController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: widget.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          gradient: widget.isUser
              ? const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFFAB74FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: widget.isUser ? null : const Color(0xFF1A0830),
          borderRadius: BorderRadius.circular(20).copyWith(
            bottomRight: widget.isUser
                ? Radius.zero
                : const Radius.circular(20),
            bottomLeft: widget.isUser ? const Radius.circular(20) : Radius.zero,
          ),
          border: widget.isUser
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.07)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                widget.text,
                style: GoogleFonts.inter(
                  color: widget.isUser
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.9),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
            if (_ytController != null)
              ClipRRect(
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
                child: YoutubePlayer(
                  controller: _ytController!,
                  showVideoProgressIndicator: true,
                  progressIndicatorColor: const Color(0xFF8B5CF6),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Animated dot pulse loader ──────────────────────────────────────────────────

class _DotPulse extends StatefulWidget {
  @override
  State<_DotPulse> createState() => _DotPulseState();
}

class _DotPulseState extends State<_DotPulse>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => Row(
        children: List.generate(3, (i) {
          final delay = i * 0.3;
          final val = ((_ctrl.value - delay).clamp(0.0, 1.0) * (1 - delay))
              .abs();
          return Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: const Color(0xFFD946EF).withValues(alpha: 0.4 + val * 0.6),
                shape: BoxShape.circle,
              ),
            ),
          );
        }),
      ),
    );
  }
}
