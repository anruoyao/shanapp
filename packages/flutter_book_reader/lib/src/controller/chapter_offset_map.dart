import '../paginator.dart';

/// Maps raw UTF-16 offsets to the reader's concatenated, indented paragraphs.
class ChapterOffsetMap {
  ChapterOffsetMap(this.body, String indent) : indentLength = indent.length {
    int rendered = 0;
    for (final (int start, String text) in readerParagraphRanges(body)) {
      _paragraphs.add((start: start, rendered: rendered, text: text));
      rendered += indentLength + text.length;
    }
    _renderedLength = rendered;
    blocks = List<ReaderBlock>.generate(
      _paragraphs.length,
      (int i) => ReaderBlock(
        text: indent + _paragraphs[i].text,
        isParagraphStart: true,
        paragraphIndex: i,
      ),
      growable: false,
    );
  }

  final String body;
  final int indentLength;
  late final ReaderPage blocks;
  final List<({int start, int rendered, String text})> _paragraphs = [];
  late final int _renderedLength;

  List<String> get paragraphs => <String>[
        for (final paragraph in _paragraphs) paragraph.text,
      ];

  int clampBodyOffset(int offset) {
    final int clamped = offset.clamp(0, body.length);
    if (clamped > 0 && clamped < body.length) {
      final int unit = body.codeUnitAt(clamped);
      final int previous = body.codeUnitAt(clamped - 1);
      if (unit >= 0xDC00 &&
          unit <= 0xDFFF &&
          previous >= 0xD800 &&
          previous <= 0xDBFF) {
        return clamped - 1;
      }
    }
    return clamped;
  }

  int bodyOffsetForBlock(ReaderBlock block, {int bodyTextOffset = 0}) {
    final paragraph = _paragraphs[block.paragraphIndex];
    final int contentStart = block.splitParagraphOffset - indentLength;
    return clampBodyOffset(paragraph.start +
        ((contentStart < 0 ? 0 : contentStart) + bodyTextOffset)
            .clamp(0, paragraph.text.length));
  }

  int toBody(int offset) {
    if (offset <= 0 || _paragraphs.isEmpty) return 0;
    if (offset >= _renderedLength) return body.length;
    final int i = _firstWhere((int i) => _paragraphs[i].rendered > offset) - 1;
    final paragraph = _paragraphs[i];
    final int within = offset - paragraph.rendered - indentLength;
    return clampBodyOffset(paragraph.start + (within < 0 ? 0 : within));
  }

  /// Gaps between visible paragraphs resolve to the next visible character.
  int toRendered(int offset) {
    if (offset <= 0 || _paragraphs.isEmpty) return 0;
    final int bodyOffset = clampBodyOffset(offset);
    final int i = _paragraphForBody(bodyOffset);
    if (i == _paragraphs.length) return _renderedLength;
    final paragraph = _paragraphs[i];
    final int within = bodyOffset - paragraph.start;
    return paragraph.rendered + (within <= 0 ? 0 : indentLength + within);
  }

  /// Paragraph and visible text offset for a scroll restore. End offsets resolve
  /// to the end of the last visible paragraph.
  (int, int)? visibleCharacterAt(int offset) {
    if (_paragraphs.isEmpty) return null;
    final int bodyOffset = clampBodyOffset(offset);
    final int i =
        _paragraphForBody(bodyOffset).clamp(0, _paragraphs.length - 1);
    final paragraph = _paragraphs[i];
    return (i, (bodyOffset - paragraph.start).clamp(0, paragraph.text.length));
  }

  int _paragraphForBody(int bodyOffset) => _firstWhere((int i) {
        final paragraph = _paragraphs[i];
        return paragraph.start + paragraph.text.length > bodyOffset;
      });

  int _firstWhere(bool Function(int) matches) {
    int low = 0;
    int high = _paragraphs.length;
    while (low < high) {
      final int mid = (low + high) ~/ 2;
      if (matches(mid)) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return low;
  }
}
