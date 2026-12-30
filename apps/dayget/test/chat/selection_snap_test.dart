import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/selection_snap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const text = '第一句完整的话。第二句有它含有的成分。第三句结束！';

  String slice(String text, AnnotationRange r) =>
      text.substring(r.start, r.end);

  test('断在半句 → 吸附到完整句子（含句号）', () {
    final start = text.indexOf('它含');
    final snapped = SelectionSnapper.snap(
      text,
      AnnotationRange(start, start + 2),
    );
    expect(slice(text, snapped), '第二句有它含有的成分。');
  });

  test('已选中整句保持原样', () {
    final start = text.indexOf('第二句');
    final end = text.indexOf('。', start) + 1;
    final snapped = SelectionSnapper.snap(text, AnnotationRange(start, end));
    expect(slice(text, snapped), '第二句有它含有的成分。');
  });

  test('跨句部分选择 → 扩成首句到末句', () {
    final start = text.indexOf('它含');
    final end = text.indexOf('第三句') + 2;
    final snapped = SelectionSnapper.snap(text, AnnotationRange(start, end));
    expect(slice(text, snapped), '第二句有它含有的成分。第三句结束！');
  });

  test('首尾空白被裁掉', () {
    final start = text.indexOf('第一句');
    final end = text.indexOf('。') + 1;
    final padded = '  第一句完整的话。  ';
    final s = padded.indexOf('第一句');
    final e = padded.indexOf('。') + 1;
    final snapped = SelectionSnapper.snap(padded, AnnotationRange(s, e));
    expect(
      snapped,
      AnnotationRange(padded.indexOf('第一句'), padded.indexOf('。') + 1),
    );
    expect(start, 0);
    expect(end, 8);
  });

  test('换行是边界且不把换行含进引用', () {
    const lines = '第一段没有标点\n第二段也没有标点';
    final start = lines.indexOf('没有');
    final snapped = SelectionSnapper.snap(
      lines,
      AnnotationRange(start, start + 2),
    );
    expect(slice(lines, snapped), '第一段没有标点');
  });

  test('英文句点：小数不当句末，句末句点补齐', () {
    const en = 'The rate is 3.5 percent. A second sentence.';
    final start = en.indexOf('percent');
    final snapped = SelectionSnapper.snap(
      en,
      AnnotationRange(start, start + 3),
    );
    expect(slice(en, snapped), 'The rate is 3.5 percent.');
  });

  test('单句超过上限 → 降级到分句边界', () {
    final longSentence = '${'甲' * 70}，${'乙' * 70}，结尾部分。';
    final start = longSentence.indexOf('乙') + 10;
    final snapped = SelectionSnapper.snap(
      longSentence,
      AnnotationRange(start, start + 2),
    );
    expect(slice(longSentence, snapped), '乙' * 70);
    expect(
      snapped.end - snapped.start,
      lessThanOrEqualTo(SelectionSnapper.maxQuoteLength),
    );
  });

  test('分句也超长时拉丁词补全到词边界；CJK 保留去空白选区', () {
    final english = List.filled(30, 'alpha beta gamma').join(' ');
    final start = english.indexOf('beta') + 1;
    final snapped = SelectionSnapper.snap(
      english,
      AnnotationRange(start, start + 2),
    );
    expect(slice(english, snapped), 'beta');

    final cjk = '甲' * 200;
    final cjkSnap = SelectionSnapper.snap(cjk, AnnotationRange(10, 12));
    expect(cjkSnap, const AnnotationRange(10, 12));
  });

  test('空串 / 越界 / 空选区原样返回不抛', () {
    expect(
      SelectionSnapper.snap('', const AnnotationRange(0, 1)),
      const AnnotationRange(0, 1),
    );
    expect(
      SelectionSnapper.snap('abc', const AnnotationRange(5, 2)),
      const AnnotationRange(5, 2),
    );
    final clamped = SelectionSnapper.snap('abc', const AnnotationRange(2, 99));
    expect(clamped.end, 3);
  });
}
