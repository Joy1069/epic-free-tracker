import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

/// 远程预计算数据的候选地址（按顺序尝试，任一成功即可）。
/// 仓库已设为公开，手机上无需登录即可下载；raw 不通时自动走 jsDelivr 镜像。
const List<String> kEnrichRemoteUrls = [
  'https://raw.githubusercontent.com/Joy1069/epic-free-tracker/main/assets/feed_enriched.json',
  'https://cdn.jsdelivr.net/gh/Joy1069/epic-free-tracker@main/assets/feed_enriched.json',
];

const String _kCacheKey = 'enrich_cache_v1';

/// 构建期预计算的数据（由 tool/enrich.dart 生成 assets/feed_enriched.json）。
///
/// 目的：把评分、好评率、口碑关键词这类"运行时拿不到或很脆弱"的字段提前算好，
/// App 打开时只读不算，网络失败也不影响这些内容。
/// 每天由 GitHub Actions 更新到仓库；App 打开时静默拉一次远程最新 JSON，
/// 比内置/缓存的新就替换并缓存到本地。
class EnrichEntry {
  final String title;
  final int? steamAppid;
  final int? metacritic;
  final int? reviewPct;
  final String? reviewDesc;
  final int? reviewCount;
  final String? reviewScope;
  final String? titleZh;
  final PcReq? minReq;
  final PcReq? recReq;
  final List<String> pros;
  final List<String> cons;
  final List<String> media;

  const EnrichEntry({
    required this.title,
    this.steamAppid,
    this.metacritic,
    this.reviewPct,
    this.reviewDesc,
    this.reviewCount,
    this.reviewScope,
    this.titleZh,
    this.minReq,
    this.recReq,
    this.pros = const [],
    this.cons = const [],
    this.media = const [],
  });

  factory EnrichEntry.fromJson(Map<String, dynamic> j) {
    int? asInt(Object? v) {
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v.trim());
      return null;
    }

    List<String> asList(Object? v) {
      if (v is! List) return const [];
      return v.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
    }

    String? asStr(Object? v) {
      if (v == null) return null;
      final s = '$v'.trim();
      return s.isEmpty ? null : s;
    }

    return EnrichEntry(
      title: '${j['title'] ?? ''}'.trim(),
      steamAppid: asInt(j['steam_appid']),
      metacritic: asInt(j['metacritic']),
      reviewPct: asInt(j['review_pct']),
      reviewDesc: asStr(j['review_desc']),
      reviewCount: asInt(j['review_count']),
      reviewScope: asStr(j['review_scope']),
      titleZh: asStr(j['title_zh']),
      minReq: PcReq.fromJson(j['min_req']),
      recReq: PcReq.fromJson(j['rec_req']),
      pros: asList(j['pros']),
      cons: asList(j['cons']),
      media: asList(j['media']),
    );
  }
}

class EnrichStore {
  final Map<String, EnrichEntry> _byTitle;
  final String generatedAt;

  EnrichStore(this._byTitle, this.generatedAt);

  EnrichStore.empty() : _byTitle = const {}, generatedAt = '';

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5]'), '');

  static DateTime _stamp(String s) =>
      DateTime.tryParse(s) ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// 把一段 JSON 文本解析成 EnrichStore；格式不对或没有游戏时返回 null。
  static EnrichStore? _parse(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final list = j['games'];
      final map = <String, EnrichEntry>{};
      if (list is List) {
        for (final e in list) {
          if (e is! Map) continue;
          final entry = EnrichEntry.fromJson(Map<String, dynamic>.from(e));
          if (entry.title.isEmpty) continue;
          map[_norm(entry.title)] = entry;
        }
      }
      if (map.isEmpty) return null;
      return EnrichStore(map, '${j['generated_at'] ?? ''}');
    } catch (_) {
      return null;
    }
  }

  /// 先读包内数据，再读上次缓存的远程数据；谁新用谁。
  /// 读不到资源（例如旧包、文件被删）时返回空表，界面自动隐藏对应行。
  static Future<EnrichStore> load() async {
    EnrichStore? bundled;
    try {
      bundled = _parse(await rootBundle.loadString('assets/feed_enriched.json'));
    } catch (_) {}

    EnrichStore? cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCacheKey);
      if (raw != null && raw.isNotEmpty) cached = _parse(raw);
    } catch (_) {}

    if (cached != null &&
        (bundled == null || _stamp(cached.generatedAt).isAfter(_stamp(bundled.generatedAt)))) {
      return cached;
    }
    return bundled ?? EnrichStore.empty();
  }

  /// 打开 App 时静默拉一次远程最新数据：
  /// 比当前（内置或缓存）新就写入本地缓存并返回新数据；没有更新或全部地址失败返回 null。
  Future<EnrichStore?> checkUpdate() async {
    final cur = _stamp(generatedAt);
    for (final url in kEnrichRemoteUrls) {
      try {
        final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
        if (r.statusCode != 200) continue;
        final body = utf8.decode(r.bodyBytes);
        final fresh = _parse(body);
        if (fresh == null) continue;
        // 第一个能访问的地址返回的是同一份数据：比当前旧/相同就不用再看下一个地址了
        if (!_stamp(fresh.generatedAt).isAfter(cur)) return null;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kCacheKey, body);
        } catch (_) {}
        return fresh;
      } catch (_) {
        // 该地址不通，换下一个
      }
    }
    return null;
  }

  EnrichEntry? forTitle(String title) => _byTitle[_norm(title)];
}
