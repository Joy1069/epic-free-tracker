import 'package:epic_free/enrich_store.dart';
import 'package:flutter_test/flutter_test.dart';

const _sample = '''
{
  "schema_version": 2,
  "generated_at": "2027-01-02T03:04:05.000Z",
  "games": [
    {
      "title": "Another Crab's Treasure",
      "title_zh": "蟹蟹寻宝奇遇",
      "steam_appid": 1887840,
      "metacritic": 76,
      "oc_score": 79,
      "review_pct": 88,
      "review_desc": "特别好评",
      "review_count": 4384,
      "recent_pct": 90,
      "recent_desc": "特别好评",
      "min_req": {"os": "Windows 10", "cpu": "2.5 GHz", "ram": 4, "gpu": "GTX 970", "dx": null, "disk": "6 GB"},
      "rec_req": null,
      "media": ["https://a/1.jpg", "https://a/2.jpg"],
      "missing": []
    },
    {
      "title": "Unknown Game",
      "missing": ["steam_match"]
    }
  ],
  "history": [
    {"title": "UNBEATABLE", "title_zh": "无可阻挡", "steam_appid": 2240620, "metacritic": 71, "review_pct": 80, "review_desc": "好评"}
  ]
}
''';

void main() {
  test('解析预计算数据：字段、缺失标记、往期档案', () {
    final s = EnrichStore.parse(_sample);
    expect(s, isNotNull);
    expect(s!.generatedAt, '2027-01-02T03:04:05.000Z');
    final e = s.forTitle("Another Crab's Treasure");
    expect(e, isNotNull);
    expect(e!.titleZh, '蟹蟹寻宝奇遇');
    expect(e.reviewPct, 88);
    expect(e.recentPct, 90);
    expect(e.ocScore, 79);
    expect(e.minReq!.ram, 4);
    expect(e.media.length, 2);
    expect(e.configPending, isFalse);
    final u = s.forTitle('Unknown Game');
    expect(u!.configPending, isTrue);
    expect(s.history.length, 1);
    expect(s.history.first.titleZh, '无可阻挡');
  });

  test('标题匹配忽略大小写与标点', () {
    final s = EnrichStore.parse(_sample)!;
    expect(s.forTitle('another crabs treasure'), isNotNull);
  });

  test('格式错误或没有游戏时返回 null', () {
    expect(EnrichStore.parse('not json'), isNull);
    expect(EnrichStore.parse('{"games": []}'), isNull);
  });

  test('isAfter 比较数据新旧', () {
    expect(EnrichStore.isAfter('2027-01-02T00:00:00Z', '2027-01-01T00:00:00Z'), isTrue);
    expect(EnrichStore.isAfter('2027-01-01T00:00:00Z', '2027-01-01T00:00:00Z'), isFalse);
    expect(EnrichStore.isAfter('', '2027-01-01T00:00:00Z'), isFalse);
    expect(EnrichStore.isAfter('2027-01-01T00:00:00Z', ''), isTrue);
  });

  test('旧版数据（无 schema_version / history / missing）也能解析', () {
    const old = '{"generated_at":"2026-12-31T00:00:00Z","games":[{"title":"X","title_zh":"某游戏","review_pct":80}]}';
    final s = EnrichStore.parse(old)!;
    expect(s.forTitle('X')!.titleZh, '某游戏');
    expect(s.history, isEmpty);
    expect(s.forTitle('X')!.missing, isEmpty);
  });

  test('解析 schema v3 决策/热度/简介字段，旧数据缺省为 null/空', () {
    const v3 = '''
{
  "schema_version": 3,
  "generated_at": "2027-01-01T04:00:00Z",
  "games": [
    {
      "title": "PAYDAY 3",
      "steam_appid": 1272080,
      "zh_support": "text",
      "avg_playtime_min": 600,
      "ccu": 1723,
      "has_demo": false,
      "release_year": 2023,
      "early_access": false,
      "features": ["单人", "在线合作", "手柄完全支持"],
      "deck": "verified",
      "steam_final_cny": 102.0,
      "steam_discount_pct": 0,
      "intro": "一款合作射击游戏。",
      "tags": ["动作", "冒险"],
      "pros": ["Coop"],
      "cons": ["Server", "Matchmaking", "Dlc"]
    }
  ]
}
''';
    final s = EnrichStore.parse(v3)!;
    final e = s.forTitle('PAYDAY 3')!;
    expect(e.zhSupport, 'text');
    expect(e.avgPlaytimeMin, 600);
    expect(e.ccu, 1723);
    expect(e.hasDemo, isFalse);
    expect(e.releaseYear, 2023);
    expect(e.earlyAccess, isFalse);
    expect(e.features, ['单人', '在线合作', '手柄完全支持']);
    expect(e.deck, 'verified');
    expect(e.steamFinalCny, 102.0);
    expect(e.steamDiscountPct, 0);
    expect(e.intro, '一款合作射击游戏。');
    expect(e.tags, ['动作', '冒险']);
    expect(e.cons.length, 3);

    final old = EnrichStore.parse(_sample)!.forTitle("Another Crab's Treasure")!;
    expect(old.zhSupport, isNull);
    expect(old.features, isEmpty);
    expect(old.intro, '');
  });
}
