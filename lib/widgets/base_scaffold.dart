// lib/widgets/base_scaffold.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:quest_lift/widgets/ai_guardian_fab.dart';

class BaseScaffold extends StatelessWidget {
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final Color backgroundColor;
  final bool showAiFab;
  final bool extendBodyBehindAppBar;
  final bool extendBody;

  const BaseScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.backgroundColor = const Color(0xFF0B0616),
    this.showAiFab = false,
    this.extendBodyBehindAppBar = false,
    this.extendBody = false,
  });

  @override
  Widget build(BuildContext context) {
    // Only show the AI FAB when a user is authenticated.
    // StreamBuilder reacts instantly to login/logout without needing a rebuild.
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: appBar,
      extendBodyBehindAppBar: extendBodyBehindAppBar,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: GridPainter())),
          body,
          if (showAiFab)
            StreamBuilder<User?>(
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, snapshot) {
                // Only render FAB when auth state is confirmed + user is logged in
                if (snapshot.connectionState == ConnectionState.active &&
                    snapshot.data != null) {
                  return const AIGuardianFAB();
                }
                return const SizedBox.shrink();
              },
            ),
        ],
      ),
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
      floatingActionButtonLocation: floatingActionButtonLocation,
      extendBody: extendBody,
    );
  }
}

class GridPainter extends CustomPainter {
  final Color gridColor;

  GridPainter({this.gridColor = const Color(0xFF8B5CF6)});

  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = gridColor.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (double i = 0; i < size.width; i += 40) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += 40) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
