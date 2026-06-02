import 'dart:io';
import 'package:http/http.dart' as http;

void main() async {
  final query = 'facebook';
  final url =
      'https://play.google.com/store/search?q=\${Uri.encodeComponent(query)}&c=apps';
  final res = await http.get(
    Uri.parse(url),
    headers: {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36',
      'Accept-Language': 'en-US,en;q=0.9',
    },
  );
  File('out.html').writeAsStringSync(res.body);
  print('Saved to out.html. Size: \${res.body.length}');
}
