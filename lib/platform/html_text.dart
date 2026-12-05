import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// 平台正文是 HTML（如 `<div id="bodybox"><p>…</p></div>`），
/// 阅读器只接受纯文本：保留段落换行、解码 `&ldquo;` 等实体。
String htmlToPlainText(String raw) {
  final input = raw.trim();
  if (input.isEmpty) return '';
  if (!input.contains('<') && !input.contains('&')) return input;

  final document = html_parser.parse(input);
  for (final node in document.querySelectorAll('script,style')) {
    node.remove();
  }
  for (final node in document.querySelectorAll('br')) {
    node.replaceWith(Text('\n'));
  }
  for (final node in document.querySelectorAll(
    'p,div,h1,h2,h3,h4,h5,h6,li,blockquote,section,article',
  )) {
    node.append(Text('\n'));
  }

  final text = (document.body ?? document.documentElement)?.text ?? '';
  return _normalize(text);
}

String _normalize(String text) {
  var value = text.replaceAll('\u00a0', ' ').replaceAll('\r\n', '\n');
  value = value.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  value = value.replaceAll(RegExp(r'\n[ \t]+'), '\n');
  value = value.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return value.trim();
}
