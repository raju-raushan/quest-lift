import 'dart:io';

void main() async {
  final dir = Directory('lib');
  int totalChanges = 0;

  await for (final file in dir.list(recursive: true)) {
    if (file is File && file.path.endsWith('.dart')) {
      String content = await file.readAsString();
      if (content.contains('.withOpacity(')) {
        String newContent = content.replaceAllMapped(
          RegExp(r'\.withOpacity\(((?:[^)(]+|\([^)(]*\))*)\)'), // matches .withOpacity(...) handling nested parens like .withOpacity(1 - value)
          (match) {
            String args = match.group(1)!;
            return '.withValues(alpha: $args)';
          },
        );
        if (content != newContent) {
          await file.writeAsString(newContent);
          totalChanges++;
          print('Updated ${file.path}');
        }
      }
    }
  }
  print('Total files updated: $totalChanges');
}
