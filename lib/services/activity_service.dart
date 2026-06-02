import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ActivityService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static String get _uid => _auth.currentUser?.uid ?? '';

  static String _getDateId(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  static Future<void> logQuestOutcome({
    required String questId,
    required String title,
    required bool success,
    String type = 'FOCUS',
    int xp = 0,
  }) async {
    if (_uid.isEmpty) return;

    final now = DateTime.now();
    final dateId = _getDateId(now);
    final historyRef = _db.collection('users').doc(_uid).collection('history').doc(dateId);

    await _db.runTransaction((txn) async {
      final doc = await txn.get(historyRef);
      
      if (!doc.exists) {
        txn.set(historyRef, {
          'date': Timestamp.fromDate(DateTime(now.year, now.month, now.day)),
          'totalXp': success ? xp : 0,
          'completedIds': success ? [questId] : [],
          'failedIds': success ? [] : [questId],
          'quests': {
            questId: {
              'title': title,
              'type': type,
              'status': success ? 'completed' : 'failed',
              'xp': xp,
            }
          }
        });
      } else {
        final data = doc.data()!;
        final currentXp = data['totalXp'] as int? ?? 0;
        final completedIds = List<String>.from(data['completedIds'] ?? []);
        final failedIds = List<String>.from(data['failedIds'] ?? []);
        final quests = Map<String, dynamic>.from(data['quests'] ?? {});

        if (success) {
          if (!completedIds.contains(questId)) {
            completedIds.add(questId);
            txn.update(historyRef, {
              'totalXp': currentXp + xp,
              'completedIds': completedIds,
            });
          }
        } else {
          if (!failedIds.contains(questId)) {
            failedIds.add(questId);
            txn.update(historyRef, {
              'failedIds': failedIds,
            });
          }
        }

        quests[questId] = {
          'title': title,
          'type': type,
          'status': success ? 'completed' : 'failed',
          'xp': xp,
        };
        txn.update(historyRef, {'quests': quests});
      }
    });

    // Also update the legacy 'activity' collection if needed for some UI
    await _db.collection('users').doc(_uid).collection('activity').doc(dateId).set({
      'lastActivity': FieldValue.serverTimestamp(),
      'status': success ? 'completed' : 'failed',
    }, SetOptions(merge: true));
  }
}
