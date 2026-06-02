import 'dart:io';

void main() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    print('lib directory not found');
    return;
  }
  
  final dartFiles = libDir.listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
      
  final regex = RegExp(r'\.withOpacity\(([^)]+)\)');
  int count = 0;
  
  for (final file in dartFiles) {
    bool fileChanged = false;
    final content = file.readAsStringSync();
    
    final newContent = content.replaceAllMapped(regex, (match) {
      fileChanged = true;
      count++;
      return '.withValues(alpha: ${match.group(1)})';
    });
    
    if (fileChanged) {
      file.writeAsStringSync(newContent);
      print('Updated ${file.path}');
    }
  }
  print('Total replacements: $count');
}
