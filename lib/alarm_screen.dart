import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';

class AlarmScreen extends StatefulWidget {
  final int alarmId;
  final String questId;
  final String questTitle;
  
  const AlarmScreen({
    super.key,
    required this.alarmId,
    required this.questId,
    required this.questTitle,
  });

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> 
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
       vsync: this,
       duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
    
    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _stopSound() {
    // Stop the local notification which is playing the sound
    final np = FlutterLocalNotificationsPlugin();
    np.cancel(id: widget.alarmId);
  }

  void _dismiss() {
    _stopSound();
    Navigator.of(context).pop();
  }

  void _startMission() {
    _stopSound();
    Navigator.of(context).pop();
    // Since we pop the overlay, the user is returned to the dashboard.
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      backgroundColor: const Color(0xFF0B0616),
      showAiFab: false,
      body: SafeArea(

        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
               AnimatedBuilder(
                 animation: _pulseAnimation,
                 builder: (context, child) {
                   return Transform.scale(
                     scale: _pulseAnimation.value,
                     child: Text(
                       'INCOMING MISSION',
                       textAlign: TextAlign.center,
                       style: GoogleFonts.orbitron(
                         color: Colors.redAccent,
                         fontSize: 32,
                         fontWeight: FontWeight.bold,
                         shadows: [
                           const BoxShadow(
                             color: Colors.redAccent,
                             blurRadius: 20,
                             spreadRadius: 5,
                           ),
                         ],
                       ),
                     ),
                   );
                 },
               ),
               const SizedBox(height: 60),
               Text(
                 widget.questTitle,
                 textAlign: TextAlign.center,
                 style: GoogleFonts.orbitron(
                   color: Colors.white,
                   fontSize: 40,
                   fontWeight: FontWeight.w900,
                 ),
               ),
               const SizedBox(height: 80),
               Row(
                 mainAxisAlignment: MainAxisAlignment.center,
                 children: [
                   OutlinedButton(
                     onPressed: _dismiss,
                     style: OutlinedButton.styleFrom(
                       foregroundColor: Colors.white54,
                       side: const BorderSide(color: Colors.white54, width: 2),
                       padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                       shape: RoundedRectangleBorder(
                         borderRadius: BorderRadius.circular(12),
                       ),
                     ),
                     child: Text(
                       'DISMISS',
                       style: GoogleFonts.orbitron(
                         fontWeight: FontWeight.bold,
                       ),
                     ),
                   ),
                   const SizedBox(width: 20),
                   ElevatedButton(
                     onPressed: _startMission,
                     style: ElevatedButton.styleFrom(
                       backgroundColor: const Color(0xFFB026FF),
                       foregroundColor: Colors.white,
                       padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                       shadowColor: const Color(0xFFB026FF).withValues(alpha: 0.5),
                       elevation: 10,
                       shape: RoundedRectangleBorder(
                         borderRadius: BorderRadius.circular(12),
                       ),
                     ),
                     child: Text(
                       'START MISSION',
                       style: GoogleFonts.orbitron(
                         fontWeight: FontWeight.bold,
                       ),
                     ),
                   ),
                 ],
               ),
            ],
          ),
        ),
      ),
    );
  }
}
