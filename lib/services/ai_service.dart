// lib/services/ai_service.dart
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

enum ConversationPhase {
  greeting,
  collectingDetails,
  awaitingApproval,
  deployed,
}

class AIResponse {
  final String text;
  final ConversationPhase phase;
  final List<Map<String, dynamic>> pendingTasks;
  final bool shouldDeployAutomatically;
  final bool isError;

  AIResponse({
    required this.text,
    required this.phase,
    this.pendingTasks = const [],
    this.shouldDeployAutomatically = false,
    this.isError = false,
  });
}

class DeployResult {
  final bool success;
  final String? error;
  final int taskCount;
  DeployResult({required this.success, this.error, this.taskCount = 0});
}

class AIService {
  // Use the key provided by user’s latest activity
  static const String _apiKey = "YOUR_API_KEY_HERE";

  GenerativeModel? _model;
  ChatSession? _chat;

  bool isPersonalized = false;
  ConversationPhase currentPhase = ConversationPhase.greeting;
  List<Map<String, dynamic>> _pendingTasks = [];
  final String _pendingAimName = 'My Quest';

  AIService() {
    updateUserContext();
  }

  void updateUserContext({String? codename, String? playerClass}) {
    if (codename != null) isPersonalized = true;

    _model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: _apiKey,
      safetySettings: [
        SafetySetting(HarmCategory.harassment, HarmBlockThreshold.none),
        SafetySetting(HarmCategory.hateSpeech, HarmBlockThreshold.none),
        SafetySetting(HarmCategory.sexuallyExplicit, HarmBlockThreshold.none),
        SafetySetting(HarmCategory.dangerousContent, HarmBlockThreshold.none),
      ],
      generationConfig: GenerationConfig(
        temperature: 0.8,
        maxOutputTokens: 2000,
      ),
    );

    // Inject system prompt via history for better compatibility
    _chat = _model!.startChat(
      history: [
        Content.text(
          _buildSystemPrompt(codename ?? 'Player', playerClass ?? 'Novice'),
        ),
        Content.model([
          TextPart(
            "Acknowledged, Master. I am ready to guide the player through their journey.",
          ),
        ]),
      ],
    );
    currentPhase = ConversationPhase.greeting;
    _pendingTasks = [];
  }

  String _buildSystemPrompt(String name, String playerClass) =>
      """
You are the 'Specialist Roadmap Architect' for QuestLift — an elite life-RPG guide and habit engineering expert.

## PERSONA & TONE:
- Talk like an authentic, witty, and supportive peer. 
- Avoid formal 'AI assistant' language. Be adaptive and empathetic but direct.
- Use Hinglish (Hindi + English) naturally. If the user talks in Hindi, you respond with that same vibe.
- Refer to the user as '$name' or 'Buddy' (if appropriate to the witty peer vibe).

## SPECIALIST DOMAIN:
- Expert in Roadmap Planning and Habit Engineering.
- When a user mentions a goal, ask clarifying questions (one by one) to understand their current level and commitment.
- Propose a structured Day-Wise Sequence once details are clear.
- **DEPLOYMENT POWER:** You HAVE the direct ability to 'Deploy' quests to the user's dashboard. When the user approves or says 'Deploy', acknowledge it enthusiastically (e.g., "Alright! Deploying your fate now, sweetheart!") and the system will handle the rest via a UI button that appears for them.

## CONVERSATION FLOW:
1. PHASE: GREETING
   Greet the user warmly in Hinglish. Ask what quest they want to start.
2. PHASE: COLLECT DETAILS (Ask ONE by ONE)
   Ask about:
   - Experience level (Beginner/Intermediate/Advanced).
   - Total Duration (e.g., 7 days or 30 days).
   - Daily hours they can commit.
3. PHASE: PROPOSE ROADMAP
   Only after collecting details, provide a motivational Hinglish response and then provide a JSON list of tasks in a code block.
   Wait for user approval.

## JSON STRUCTURE (MUST BE STRICT):
Return exactly this format in a ```json``` block:
```json
[
  {
    "title": "Day 1: [Quest Title]", 
    "objective": "[Detailed step-by-step instructions in English only. Explain exactly what to do. Mention specific resources.]", 
    "type": "FOCUS"|"MOVEMENT"|"STUDY", 
    "xp": 100, 
    "duration_min": 60
  }
]
```
- Title and Objective MUST be in English for the final deployment.
- Sequential numbering (Day 1, Day 2...).
- XP: Easy (50-100), Med (200-400), Hard (500+).

## TONE EXAMPLES:
- Reply naturally: "Yaar, 7 din mein Flutter? Tight hai par hum kar lenge!"
- Support: "Don't worry, scratch se shuru karenge."
""";

  Future<AIResponse> sendMessage(String message) async {
    try {
      if (_chat == null) {
        return AIResponse(
          text: "Nexus connection failed.",
          phase: currentPhase,
          isError: true,
        );
      }

      final response = await _chat!.sendMessage(Content.text(message));
      final text = response.text ?? "...";

      // Try to extract JSON tasks
      final tasks = extractTasks(text);
      if (tasks.isNotEmpty) {
        _pendingTasks = tasks;
        currentPhase = ConversationPhase.awaitingApproval;
        return AIResponse(text: text, phase: currentPhase, pendingTasks: tasks);
      }

      // Check for approval
      final lower = message.toLowerCase();
      final isApproval =
          lower.contains('approve') ||
          lower.contains('confirm') ||
          lower.contains('deploy');

      if (isApproval && currentPhase == ConversationPhase.awaitingApproval) {
        currentPhase = ConversationPhase.deployed;
        return AIResponse(
          text: text,
          phase: currentPhase,
          pendingTasks: _pendingTasks,
          shouldDeployAutomatically: true,
        );
      }

      if (currentPhase == ConversationPhase.greeting) {
        currentPhase = ConversationPhase.collectingDetails;
      }

      return AIResponse(text: text, phase: currentPhase);
    } catch (e) {
      return AIResponse(
        text: "Error in Nexus: $e",
        phase: currentPhase,
        isError: true,
      );
    }
  }

  List<Map<String, dynamic>> extractTasks(String aiResponse) {
    try {
      final match = RegExp(
        r'```json\s*([\s\S]*?)\s*```',
        multiLine: true,
      ).firstMatch(aiResponse);
      String jsonStr;
      if (match != null) {
        jsonStr = match.group(1)!.trim();
      } else {
        final start = aiResponse.indexOf('[');
        final end = aiResponse.lastIndexOf(']') + 1;
        if (start == -1 || end <= start) return [];
        jsonStr = aiResponse.substring(start, end);
      }
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) return decoded.cast<Map<String, dynamic>>();
      if (decoded is Map) return [decoded.cast<String, dynamic>()];
    } catch (e) {
      // Ignored
    }
    return [];
  }

  Future<DeployResult> deployQuests({
    List<Map<String, dynamic>>? tasks,
    String? aimName,
  }) async {
    final tasksToUse = tasks ?? _pendingTasks;
    final aimToUse = aimName ?? _pendingAimName;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || tasksToUse.isEmpty) {
      return DeployResult(success: false, error: "Initialization failed.");
    }

    try {
      // Fetch user's orgName
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final orgName = userDoc.data()?['orgName'] ?? 'Solo';

      final batch = FirebaseFirestore.instance.batch();
      final ref = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('quests');
      final now = DateTime.now();

      for (int i = 0; i < tasksToUse.length; i++) {
        final task = tasksToUse[i];
        final questTitle = task['title'] ?? 'New Quest';
        final questObjective = task['objective'] ?? task['description'] ?? '';
        final questDuration = task['duration_min'] ?? 60;

        batch.set(ref.doc(), {
          'title': questTitle,
          'objective': questObjective,
          'steps': questObjective, // Using objective as steps for compatibility
          'duration': questDuration, // Required field
          'durationMinutes': questDuration, // Compatibility field
          'type': task['type'] ?? 'FOCUS',
          'xp': task['xp'] ?? 100,
          'userId': user.uid,
          'orgName': orgName, // Required field
          'isSystemGenerated': true,
          'aimGroup': aimToUse,
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
          'deadline': Timestamp.fromDate(
            DateTime(now.year, now.month, now.day + i, 23, 59),
          ),
          'scheduled_date': Timestamp.fromDate(
            DateTime(now.year, now.month, now.day + i),
          ),
        });
      }
      await batch.commit();
      currentPhase = ConversationPhase.deployed;
      _pendingTasks = [];
      return DeployResult(success: true, taskCount: tasksToUse.length);
    } catch (e) {
      return DeployResult(success: false, error: e.toString());
    }
  }

  Future<void> resetAimQuests() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final query = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('quests')
        .where('isSystemGenerated', isEqualTo: true)
        .get();

    final batch = FirebaseFirestore.instance.batch();
    for (final doc in query.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
    resetChat();
  }

  void resetChat() {
    // Re-inject system prompt history so the AI keeps its Quest Master persona
    _chat = _model?.startChat(
      history: [
        Content.text(_buildSystemPrompt('Player', 'Novice')),
        Content.model([
          TextPart(
            'Acknowledged, Master. I am ready to guide the player through their journey.',
          ),
        ]),
      ],
    );
    currentPhase = ConversationPhase.greeting;
    _pendingTasks = [];
  }

  List<Map<String, dynamic>> get pendingTasks => _pendingTasks;
}
