import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';

void main() {
  runApp(const QuestLiftApp());
}

class QuestLiftApp extends StatelessWidget {
  const QuestLiftApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: const QuestLiftSplash(),
    );
  }
}

class QuestLiftSplash extends StatefulWidget {
  final VoidCallback? onComplete;
  const QuestLiftSplash({super.key, this.onComplete});

  @override
  State<QuestLiftSplash> createState() => _QuestLiftSplashState();
}

class _QuestLiftSplashState extends State<QuestLiftSplash> {
  double _progressValue = 0.0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _startLoading();
  }

  void _startLoading() {
    Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_progressValue >= 1.0) {
        timer.cancel();
        setState(() {
          _isLoading = false;
        });
      } else {
        setState(() {
          _progressValue += 0.02;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      showAiFab: false,
      backgroundColor: const Color(0xFF0B0616),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 20),

              /// Top system text
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  Text(
                    "SYS_VER. 2.0.4",
                    style: TextStyle(
                      color: Colors.purpleAccent,
                      fontSize: 12,
                      letterSpacing: 1.5,
                    ),
                  ),
                  Text(
                    "SIGNAL_LOCKED",
                    style: TextStyle(
                      color: Colors.purpleAccent,
                      fontSize: 12,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),

              const Spacer(),

              /// Logo - Switched to appLogo.png
              Image.asset(
                'assets/images/appLogo.png',
                width: 120,
                height: 120,
              ),

              const SizedBox(height: 24),

              /// App title
              RichText(
                text: const TextSpan(
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                  children: [
                    TextSpan(
                      text: "QUEST",
                      style: TextStyle(color: Colors.white),
                    ),
                    TextSpan(
                      text: "LIFT",
                      style: TextStyle(color: Color(0xFF8B5CF6)),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              Text(
                "Level up your life.",
                textAlign: TextAlign.center,
                style: GoogleFonts.orbitron(
                  color: Colors.white70,
                  fontSize: 14,
                  letterSpacing: 1.2,
                ),
              ),

              const SizedBox(height: 40),

              /// Progress section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "CORE MODULE\nSYNCING PLAYER DATA...",
                    style: TextStyle(
                      color: Colors.purpleAccent,
                      fontSize: 12,
                      height: 1.5,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    '${(_progressValue * 100).toInt()}%',
                    style: const TextStyle(
                      color: Colors.purpleAccent,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              /// Progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: _progressValue,
                  minHeight: 8,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFFB026FF),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              /// Micro text
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  Text(
                    "DATA_STREAM_A_002",
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    "XP_ALLOCATION_BUFFER",
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),

              const Spacer(),

              /// Start button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isLoading
                        ? Colors.grey
                        : const Color(0xFF8B5CF6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  onPressed: _isLoading
                      ? null
                      : () {
                          if (widget.onComplete != null) {
                            widget.onComplete!();
                          } else {
                            // Navigate to AuthWrapper via named route to avoid circular dependency
                            Navigator.pushReplacementNamed(context, '/auth');
                          }
                        },
                  child: Text(
                    "START QUEST",
                    style: GoogleFonts.orbitron(
                      fontSize: 16,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                      color: _isLoading ? Colors.black54 : Colors.white,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              const Text(
                "INITIALIZE INTERFACE",
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 10,
                  letterSpacing: 2,
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
