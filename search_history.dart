import 'dart:io';

void main() async {
  final appData = Platform.environment['APPDATA'];
  final localAppData = Platform.environment['LOCALAPPDATA'];

  final searchDirs = <String>[];
  if (appData != null) searchDirs.add('$appData\\Code\\User\\History');

  if (localAppData != null) {
    final googleDir = Directory('$localAppData\\Google');
    if (googleDir.existsSync()) {
      for (final entity in googleDir.listSync()) {
        if (entity is Directory && entity.path.contains('AndroidStudio')) {
          searchDirs.add('${entity.path}\\LocalHistory');
        }
      }
    }
  }

  final foundFiles = <String>[];

  for (final dirPath in searchDirs) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) continue;

    for (final entity in dir.listSync(recursive: true)) {
      if (entity is File) {
        try {
          final content = entity.readAsStringSync();
          if (content.contains('class RegistrationScreen') &&
              content.contains('emailCtrl')) {
            foundFiles.add(entity.path);
          }
        } catch (_) {}
      }
    }
  }

  final out = File('search_history_results.txt');
  out.writeAsStringSync('RESULTS:\n');
  for (final file in foundFiles) {
    out.writeAsStringSync('$file\n', mode: FileMode.append);
  }
}
