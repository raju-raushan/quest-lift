// lib/widgets/ai_guardian_fab.dart
import 'package:flutter/material.dart';
import 'package:quest_lift/screens/chat_master_screen.dart';
import 'package:quest_lift/services/ai_service.dart';

class AIGuardianFAB extends StatefulWidget {
  const AIGuardianFAB({super.key});

  @override
  State<AIGuardianFAB> createState() => _AIGuardianFABState();
}

class _AIGuardianFABState extends State<AIGuardianFAB> {
  final AIService _aiService = AIService();
  Offset _position = const Offset(20, 20);
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final size = MediaQuery.of(context).size;
      _position = Offset(size.width - 80, size.height - 200);
      _isInitialized = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: _position.dx,
      top: _position.dy,
      child: Draggable(
        feedback: _buildFAB(context, isDragging: true),
        childWhenDragging: const SizedBox(),
        onDragEnd: (details) {
          setState(() => _position = details.offset);
        },
        child: _buildFAB(context),
      ),
    );
  }

  Widget _buildFAB(BuildContext context, {bool isDragging = false}) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatMasterScreen(aiService: _aiService),
          ),
        );
      },
      child: Material(
        elevation: isDragging ? 0 : 12,
        shape: const CircleBorder(),
        color: Colors.transparent,
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.5),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
            gradient: const LinearGradient(
              colors: [Color(0xFF8B5CF6), Color(0xFFD946EF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(Icons.psychology, color: Colors.white, size: 36),
        ),
      ),
    );
  }
}
