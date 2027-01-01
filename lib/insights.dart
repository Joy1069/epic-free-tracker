import 'judge.dart';

/// 仅保留字母、数字与中文，用于标题归一化匹配。
String normalizeTitle(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5]'), '');

/// 清理 Steam 返回的中文名：
/// - 与英文名相同（只差空格/大小写）→ 返回 null，避免标题重复；
/// - "PAYDAY3 (收获日3)" 这类「英文 (中文)」→ 只保留括号里的中文。
String? cleanZhTitle(String title, String? zh) {
  if (zh == null) return null;
  final raw = zh.trim();
  if (raw.isEmpty) return null;
  final nt = normalizeTitle(title);
  final nz = normalizeTitle(raw);
  if (nt.isNotEmpty && nz == nt) return null;
  final m = RegExp(r'^(.+?)[（(]([^（）()]+)[）)]\s*$').firstMatch(raw);
  if (m != null) {
    final outside = normalizeTitle(m.group(1)!);
    final inner = m.group(2)!.trim();
    if (inner.isNotEmpty && outside.isNotEmpty &&
        (outside == nt || (nt.isNotEmpty && (nt.contains(outside) || outside.contains(nt))))) {
      return inner;
    }
  }
  return raw;
}

/// 简介速读：取第一句作为一句话摘要（过长时截断，不臆造内容）。
String firstSentence(String text, {int maxChars = 52}) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return '';
  var cut = -1;
  for (var i = 0; i < t.length; i++) {
    final ch = t[i];
    if ('。！？!?'.contains(ch)) {
      cut = i + 1;
      break;
    }
    if (ch == '.' && (i + 1 >= t.length || t[i + 1] == ' ')) {
      cut = i + 1;
      break;
    }
  }
  var s = cut > 0 ? t.substring(0, cut).trim() : t;
  if (s.length > maxChars) {
    s = '${s.substring(0, maxChars).trimRight()}…';
  }
  return s;
}

/// 推荐等级（透明规则，仅依据已抓到的公开数据，不臆造）。
/// tier: 3 强烈推荐 / 2 值得一领 / 1 口碑一般 / 0 口碑翻车 / -1 数据待补全
class RecGrade {
  final String label;
  final int tier;
  const RecGrade(this.label, this.tier);
}

RecGrade recommendOf({int? pct, int? meta}) {
  if (pct == null && meta == null) return const RecGrade('口碑待补全', -1);
  if ((pct != null && pct < 50) || (meta != null && meta < 50)) {
    return const RecGrade('口碑翻车', 0);
  }
  if ((pct != null && pct >= 85) || (meta != null && meta >= 82)) {
    return const RecGrade('强烈推荐', 3);
  }
  if ((pct != null && pct >= 70) || (meta != null && meta >= 70)) {
    return const RecGrade('值得一领', 2);
  }
  return const RecGrade('口碑一般', 1);
}

/// 近 30 天好评率相对全部好评率的变化。
class TrendInfo {
  final String text;
  final int direction; // 1 上升 / 0 持平 / -1 下降
  const TrendInfo(this.text, this.direction);
}

TrendInfo? trendOf(int? recentPct, int? allPct) {
  if (recentPct == null || allPct == null) return null;
  final diff = recentPct - allPct;
  if (diff >= 3) return TrendInfo('较整体上升 $diff 个点', 1);
  if (diff <= -3) return TrendInfo('较整体下降 ${-diff} 个点', -1);
  return const TrendInfo('与整体持平', 0);
}

/// 你的电脑：一句话短结论（用于速览条 / 分享卡片）
String shortPcVerdict(VerdictLevel? level) {
  switch (level) {
    case VerdictLevel.unfilled:
      return '未设置配置';
    case VerdictLevel.none:
      return '型号未收录';
    case VerdictLevel.ok:
      return '流畅运行';
    case VerdictLevel.partial:
      return '勉强能玩';
    case VerdictLevel.fail:
      return '带不动';
    case null:
      return '配置未知';
  }
}

String? zhSupportLabel(String? v) {
  switch (v) {
    case 'audio':
      return '中文语音';
    case 'text':
      return '中文字幕';
    case 'none':
      return '无中文';
    default:
      return null;
  }
}

String? formatPlaytime(int? minutes) {
  if (minutes == null || minutes <= 0) return null;
  final h = minutes / 60;
  if (h < 1) return '$minutes 分钟';
  if (h >= 10) return '${h.round()} 小时';
  final s = h.toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s} 小时';
}

String formatCount(int n) {
  if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)} 万';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
