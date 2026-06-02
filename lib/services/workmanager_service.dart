import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:workmanager/workmanager.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    // 1. Initialize Firebase inside the background task
    await Firebase.initializeApp();

    if (task == "checkQuestsDeadline") {
      final now = DateTime.now();
      final db = FirebaseFirestore.instance;
      final auth = FirebaseAuth.instance;

      try {
        final user = auth.currentUser;
        if (user == null) return Future.value(true);

        // Targeted check for the current user's active quests
        // Scan all 'active' quests regardless of type
        final questsSnap = await db
            .collection('users')
            .doc(user.uid)
            .collection('quests')
            .where('status', isEqualTo: 'active')
            .get();

        int missedCount = 0;
        for (var questDoc in questsSnap.docs) {
          final data = questDoc.data();
          final deadline = (data['deadline'] as Timestamp?)?.toDate();

          if (deadline != null && deadline.isBefore(now)) {
            await questDoc.reference.update({'status': 'FAILED'});
            missedCount++;
          }
        }

        if (missedCount > 0) {
          // Increment the user's failed missions counter
          await db.collection('users').doc(user.uid).update({
            'failedMissions': FieldValue.increment(missedCount),
          });
        }
      } catch (e) {
        debugPrint("WorkManager Task Error: $e");
      }
    }
    return Future.value(true);
  });
}

class WorkmanagerService {
  static void initialize() {
    Workmanager().initialize(callbackDispatcher);
  }

  static void registerDeadlineCheck() {
    Workmanager().registerPeriodicTask(
      "1",
      "checkQuestsDeadline",
      frequency: const Duration(hours: 1),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}
