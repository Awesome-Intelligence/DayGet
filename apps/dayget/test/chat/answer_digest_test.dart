import 'package:dayget/chat/answer_digest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('按换行拆分：第一行结论，其余为依据', () {
    final d = AnswerDigester.split('一般不超过一个月租金。\n依据是当地租赁条例和司法实践。');
    expect(d.conclusion, '一般不超过一个月租金。');
    expect(d.basis, '依据是当地租赁条例和司法实践。');
    expect(d.hasBasis, isTrue);
  });

  test('按首句句末标点拆分（中文）', () {
    final d = AnswerDigester.split('可以随时解约且不用付违约金。原文写了漏水、甲醛超标等情形。');
    expect(d.conclusion, '可以随时解约且不用付违约金。');
    expect(d.basis, '原文写了漏水、甲醛超标等情形。');
  });

  test('英文句点拆分，小数不当作句末', () {
    final d = AnswerDigester.split(
      'The rate is 3.14 today. It rose last month.',
    );
    expect(d.conclusion, 'The rate is 3.14 today.');
    expect(d.basis, 'It rose last month.');
    // 只有一句（带小数）不拆。
    final one = AnswerDigester.split('The rate is 3.14 today');
    expect(one.conclusion, 'The rate is 3.14 today');
    expect(one.hasBasis, isFalse);
  });

  test('没有句末标点/换行时整段作为结论', () {
    final d = AnswerDigester.split('光合作用是…');
    expect(d.conclusion, '光合作用是…');
    expect(d.hasBasis, isFalse);
  });

  test('去掉「结论：/依据：」前缀与列表符号', () {
    final d = AnswerDigester.split('结论：可以解约\n依据：- 原文写了影响居住安全的情形');
    expect(d.conclusion, '可以解约');
    expect(d.basis, '原文写了影响居住安全的情形');
  });

  test('空文本安全返回空结论', () {
    final d = AnswerDigester.split('   ');
    expect(d.conclusion, '');
    expect(d.hasBasis, isFalse);
  });
}
