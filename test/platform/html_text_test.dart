import 'package:book/platform/html_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converts paragraph html into plain text lines', () {
    const html =
        '<div id="bodybox"><p>龙国特种兵嬴子婴睁开眼。</p>'
        '<p>&ldquo;这是哪里？&rdquo;</p></div>';

    expect(htmlToPlainText(html), '龙国特种兵嬴子婴睁开眼。\n“这是哪里？”');
  });

  test('keeps line breaks and strips scripts and styles', () {
    const html =
        '<style>.x{color:red}</style>'
        '<p>第一行<br/>第二行</p>'
        '<script>alert(1)</script>';

    expect(htmlToPlainText(html), '第一行\n第二行');
  });

  test('decodes entities and normalizes blank lines', () {
    const html = '<p>&nbsp;甲&nbsp;&amp;&nbsp;乙</p><p></p><p>丙</p>';

    expect(htmlToPlainText(html), '甲 & 乙\n\n丙');
  });

  test('returns plain input untouched and empty input as empty', () {
    expect(htmlToPlainText('  纯文本正文  '), '纯文本正文');
    expect(htmlToPlainText(''), '');
  });
}
