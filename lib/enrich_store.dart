import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'data.dart';

/// 构建期预计算的数据（由 tool/enrich.dart 生成 assets/feed_enriched.json）。
///
/// 目的：把评分、好评率、口碑关键词这类"运行时拿不到或很脆弱"的字段提前算好，
/// App 打开时只读不算，网络失败也不影响这些内容。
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

  /// 读不到资源（例如旧包、文件被删）时返回空表，界面自动隐藏对应行。
  static Future<EnrichStore> load() async {
    try {
      final raw = await rootBundle.loadString('assets/feed_enriched.json');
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
      return EnrichStore(map, '${j['generated_at'] ?? ''}');
    } catch (_) {
      return EnrichStore.empty();
    }
  }

  EnrichEntry? forTitle(String title) => _byTitle[_norm(title)];
}