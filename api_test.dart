import 'dart:io';

import 'package:html/parser.dart' as parser;
import 'package:http/http.dart' as http;

void main() async {
  final res = await http.get(
    Uri.parse('https://play.google.com/store/search?q=facebook&c=apps'),
    headers: {'User-Agent': 'Mozilla/5.0'},
  );
  var document = parser.parse(res.body);
  var anchors = document.querySelectorAll('a[href^="/store/apps/details?id="]');
  if (anchors.isNotEmpty) {
    File('out.html').writeAsStringSync(anchors.first.outerHtml);
    print('Saved first anchor to out.html');
  }
}
