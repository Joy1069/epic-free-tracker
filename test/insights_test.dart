import 'package:epic_free/insights.dart';
import 'package:epic_free/judge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('中文名清理：去掉与英文重复的标题与嵌套括号', () {
    expect(cleanZhTitle('PAYDAY 3', 'PAYDAY3 (收获日3)'), '收获日3');
    expect(cleanZhTitle("Another Crab's Treasure", '蟹蟹寻宝奇遇'), '蟹蟹寻宝奇遇');
    expect(cleanZhTitle('Foo', 'Foo'), isNull);
    expect(cleanZhTitle('Foo', '  '), isNull);
  });

  test('简介速读取第一句并截断过长内容', () {
    expect(firstSentence('这是一款动作游戏。还有很多内容。'), '这是一款动作游戏。');
    expect(firstSentence('Short sentence. Second one.'), 'Short sentence.');
    final long = '${'很长' * 40}。';
    final s = firstSentence(long);
    expect(s.length, lessThanOrEqualTo(53));
    expect(s.endsWith('…'), isTrue);
  });

  test('推荐等级透明规则', () {
    expect(recommendOf(pct: null, meta: null).tier, -1);
    expect(recommendOf(pct: 28, meta: 66).label, '口碑翻车');
    expect(recommendOf(pct: 88, meta: null).label, '强烈推荐');
    expect(recommendOf(pct: 72, meta: null).label, '值得一领');
    expect(recommendOf(pct: 60, meta: 65).label, '口碑一般');
  });

  test('口碑趋势判断', () {
    expect(trendOf(null, 80), isNull);
    expect(trendOf(90, 80)!.direction, 1);
    expect(trendOf(70, 80)!.direction, -1);
    expect(trendOf(82, 80)!.direction, 0);
  });

  test('标签辅助格式化', () {
    expect(zhSupportLabel('audio'), '中文语音');
    expect(zhSupportLabel('text'), '中文字幕');
    expect(zhSupportLabel('none'), '无中文');
    expect(zhSupportLabel(null), isNull);
    expect(zhSupportLabel('weird'), isNull);
    expect(formatPlaytime(45), '45 分钟');
    expect(formatPlaytime(90), '1.5 小时');
    expect(formatPlaytime(600), '10 小时');
    expect(formatCount(1723), '1.7k');
    expect(shortPcVerdict(VerdictLevel.ok), '流畅运行');
    expect(shortPcVerdict(VerdictLevel.fail), '带不动');
  });
}
