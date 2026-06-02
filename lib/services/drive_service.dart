import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

/// A simple [http.Client] that adds the Google Auth headers.
class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}

class DriveService {
  static final DriveService _instance = DriveService._internal();
  factory DriveService() => _instance;
  DriveService._internal();

  static const String _fileName = "quest_history.json";

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [
      'email',
      'profile',
      'https://www.googleapis.com/auth/drive.appdata',
    ],
  );

  /// Helper: Get an authenticated Drive API instance.
  Future<drive.DriveApi?> _getDriveApi() async {
    try {
      // 1. Ensure user is signed in (silent sign-in)
      var account = _googleSignIn.currentUser;
      account ??= await _googleSignIn.signInSilently();

      if (account == null) {
        debugPrint("DriveService: User is not signed in.");
        return null;
      }

      // 2. Get auth headers from the account
      final headers = await account.authHeaders;
      final client = GoogleAuthClient(headers);

      // 3. Construct Drive API
      return drive.DriveApi(client);
    } catch (e) {
      debugPrint("DriveService: Error getting Drive API - $e");
      return null;
    }
  }

  /// ── UPLOAD BACKUP ────────────────────────────────────────────────────────
  /// Saves or updates 'quest_history.json' in the appDataFolder.
  Future<bool> uploadChatBackup(String jsonContent) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) return false;

    try {
      // 1. Search for existing file in appDataFolder
      final query = "name = '$_fileName' and 'appDataFolder' in parents";
      final fileList = await driveApi.files.list(
        q: query,
        spaces: 'appDataFolder',
        $fields: "files(id, name)",
      );

      final driveFile = drive.File();
      driveFile.name = _fileName;

      final bytes = utf8.encode(jsonContent);
      final media = drive.Media(
        Stream.value(bytes),
        bytes.length,
        contentType: 'application/json',
      );

      if (fileList.files != null && fileList.files!.isNotEmpty) {
        // UPDATE Existing
        final fileId = fileList.files!.first.id!;
        debugPrint("DriveService: Updating existing file $fileId");
        await driveApi.files.update(driveFile, fileId, uploadMedia: media);
      } else {
        // CREATE New
        debugPrint("DriveService: Creating new backup file.");
        driveFile.parents = ["appDataFolder"];
        await driveApi.files.create(driveFile, uploadMedia: media);
      }
      return true;
    } catch (e) {
      debugPrint("DriveService: Upload error - $e");
      return false;
    }
  }

  /// ── FETCH BACKUP ─────────────────────────────────────────────────────────
  /// Retrieves the JSON string from Drive.
  Future<String?> fetchChatBackup() async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) return null;

    try {
      // 1. Search for the file
      final query = "name = '$_fileName' and 'appDataFolder' in parents";
      final fileList = await driveApi.files.list(
        q: query,
        spaces: 'appDataFolder',
        $fields: "files(id, name)",
      );

      if (fileList.files == null || fileList.files!.isEmpty) {
        debugPrint("DriveService: No backup file found.");
        return null;
      }

      // 2. Download the content
      final fileId = fileList.files!.first.id!;
      final media =
          await driveApi.files.get(
                fileId,
                downloadOptions: drive.DownloadOptions.fullMedia,
              )
              as drive.Media;

      // Read stream to string
      final List<int> bytes = [];
      await for (var chunk in media.stream) {
        bytes.addAll(chunk);
      }

      return utf8.decode(bytes);
    } catch (e) {
      debugPrint("DriveService: Fetch error - $e");
      return null;
    }
  }
}
