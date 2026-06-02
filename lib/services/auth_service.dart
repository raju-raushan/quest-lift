import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart' as g_auth;

class AuthService {
  //////////////////////////////////////////////////////////////
  /// INSTANCES
  //////////////////////////////////////////////////////////////

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final g_auth.GoogleSignIn _googleSignIn = g_auth.GoogleSignIn(
    scopes: [
      'email',
      'profile',
      'https://www.googleapis.com/auth/drive.appdata',
    ],
  );

  //////////////////////////////////////////////////////////////
  /// AUTH STATE STREAM
  //////////////////////////////////////////////////////////////

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  //////////////////////////////////////////////////////////////
  /// EMAIL OPERATIONS
  //////////////////////////////////////////////////////////////

  Future<bool> checkEmailExists(String email) async {
    try {
      final snap = await _db
          .collection('users')
          .where('email', isEqualTo: email.trim())
          .limit(1)
          .get();
      return snap.docs.isNotEmpty;
    } catch (e) {
      debugPrint("Email Check Error: $e");
      return false;
    }
  }

  //////////////////////////////////////////////////////////////
  /// EMAIL SIGN UP + FIRESTORE PROFILE CREATE
  //////////////////////////////////////////////////////////////

  Future<User?> signUpWithEmail({
    required String email,
    required String password,
    required String codename,
    required String country,
    required String state,
    required String city,
    required String playerClass,

    // ── New persona/role fields ──────────────────────────────────────────
    String role = 'student', // e.g. student | faculty | employee | coach
    String orgName = '', // guild name (college / company)
    String orgCity = '', // city of the organisation
    double? geoLat,
    double? geoLng,
    double? geoRadius,
  }) async {
    try {
      debugPrint("Starting signup...");

      /// CREATE AUTH ACCOUNT
      UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      User? user = credential.user;

      if (user == null) {
        debugPrint("User creation failed");
        return null;
      }

      debugPrint("Auth account created: ${user.uid}");

      ////////////////////////////////////////////////////////////
      /// CREATE FIRESTORE PROFILE
      ////////////////////////////////////////////////////////////

      await _db.collection('users').doc(user.uid).set({
        /// BASIC
        "uid": user.uid,
        "email": email.trim(),
        "codename": codename.trim(),

        /// LOCATION
        "country": country,
        "state": state,
        "city": city,

        /// PLAYER INFO
        "playerClass": playerClass,
        "role": role, // learner vs mentor role
        "rank": "ALPHA",
        "level": 1,
        "xp": 0,
        "streak": 0,

        /// GUILD / ORG (for leaderboard grouping)
        // Consolidating 'guild' and 'orgName' to use the same field value
        "guild": orgName.trim().isNotEmpty ? orgName.trim() : "UNASSIGNED",
        "guildName": orgName.trim().isNotEmpty ? orgName.trim() : "UNASSIGNED",
        "orgName": orgName.trim(),
        "orgCity": orgCity.trim(),

        "questsCompleted": 0,
        "failedMissions": 0,

        /// FIRST TIME FLAGS
        "isFirstSyncDone": false,

        /// TIMESTAMP
        "createdAt": FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // If the user is a mentor, save the guild name to the global guilds collection
      bool isMentor = ['faculty', 'coach', 'manager'].contains(role);
      if (isMentor && orgName.trim().isNotEmpty && orgName.trim() != 'Self') {
        final guildData = <String, dynamic>{
          'name': orgName.trim(),
          'createdAt': FieldValue.serverTimestamp(),
        };
        if (geoLat != null && geoLng != null) {
          guildData['geoLat'] = geoLat;
          guildData['geoLng'] = geoLng;
          if (geoRadius != null) guildData['geoRadius'] = geoRadius;
        }
        await _db.collection('guilds').doc(orgName.trim()).set(guildData, SetOptions(merge: true));
      }

      debugPrint("Firestore profile created");

      ////////////////////////////////////////////////////////////
      /// SEND EMAIL VERIFICATION (OPTIONAL)
      ////////////////////////////////////////////////////////////

      await user.sendEmailVerification();

      return user;
    } on FirebaseAuthException catch (e) {
      debugPrint("FirebaseAuthException: ${e.code}");
      debugPrint("Message: ${e.message}");

      return null;
    } catch (e) {
      debugPrint("Unknown signup error: $e");

      return null;
    }
  }

  //////////////////////////////////////////////////////////////
  /// EMAIL LOGIN
  //////////////////////////////////////////////////////////////

  Future<User?> loginWithEmail(String email, String password) async {
    try {
      UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      debugPrint("Login successful");

      return credential.user;
    } on FirebaseAuthException catch (e) {
      debugPrint("Login Error Code: ${e.code}");
      debugPrint("Login Error Message: ${e.message}");
      // Rethrow to handle in the UI
      rethrow;
    } catch (e) {
      debugPrint("Unknown Login Error: $e");
      rethrow;
    }
  }

  //////////////////////////////////////////////////////////////
  /// GOOGLE SIGN IN
  //////////////////////////////////////////////////////////////

  Future<User?> signInWithGoogle() async {
    try {
      final g_auth.GoogleSignInAccount? googleUser = await _googleSignIn
          .signIn();

      if (googleUser == null) return null;

      final g_auth.GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      UserCredential userCredential = await _auth.signInWithCredential(
        credential,
      );

      return userCredential.user;
    } on FirebaseAuthException catch (e) {
      debugPrint("Google Sign-In Firebase Error: ${e.code}");
      rethrow;
    } catch (e) {
      debugPrint("Google Sign-In Error: $e");
      rethrow;
    }
  }

  //////////////////////////////////////////////////////////////
  /// GET CURRENT USER DATA
  //////////////////////////////////////////////////////////////

  Future<DocumentSnapshot?> getUserData() async {
    try {
      User? user = _auth.currentUser;

      if (user == null) return null;

      return await _db
          .collection('users')
          .doc(user.uid)
          .get(const GetOptions(source: Source.serverAndCache));
    } catch (e) {
      debugPrint("Fetch user error: $e");

      return null;
    }
  }

  //////////////////////////////////////////////////////////////
  /// GET CURRENT USER OBJECT
  //////////////////////////////////////////////////////////////

  User? getCurrentUser() {
    return _auth.currentUser;
  }

  //////////////////////////////////////////////////////////////
  /// LOGOUT
  //////////////////////////////////////////////////////////////

  Future<void> logout() async {
    try {
      await _googleSignIn.signOut();

      await _auth.signOut();

      debugPrint("Logout successful");
    } catch (e) {
      debugPrint("Logout error: $e");
    }
  }
}
