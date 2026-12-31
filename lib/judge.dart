import 'data.dart';
import 'state.dart';

/// ---------------- 硬件型号解析 ----------------
String _key(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

String _num(String s) {
  final m = RegExp(r'\d{3,5}').firstMatch(s);
  return m?.group(0) ?? '';
}

class CpuSpec {
  final String name;
  final String key;
  final String num;
  final int cores;
  final int threads;
  final double score;
  final String igpu;
  final int pop;
  CpuSpec({
    required this.name,
    required this.key,
    required this.num,
    required this.cores,
    required this.threads,
    required this.score,
    required this.igpu,
    required this.pop,
  });

  String get fullName {
    if (RegExp(r'^i[3579]-').hasMatch(name)) return 'Intel Core $name';
    if (RegExp(r'^R[3579]-').hasMatch(name)) return 'AMD Ryzen ${name.substring(1).replaceFirst('-', ' ')}';
    if (name.startsWith('Ultra')) return 'Intel Core $name';
    return name;
  }
}

class GpuSpec {
  final String name;
  final String key;
  final String num;
  final double score;
  final int vram;
  final int pop;
  GpuSpec({
    required this.name,
    required this.key,
    required this.num,
    required this.score,
    required this.vram,
    required this.pop,
  });

  String get fullName {
    if (RegExp(r'^(RTX|GTX|GT )').hasMatch(name)) return 'NVIDIA $name';
    if (name.startsWith('RX')) return 'AMD Radeon $name';
    if (name.startsWith('Arc')) return 'Intel $name';
    return name;
  }
}

List<CpuSpec> _parseCpus(String raw) {
  final seen = <String>{};
  final out = <CpuSpec>[];
  for (final line in raw.trim().split('\n')) {
    final p = line.split('|');
    if (p.length < 4) continue;
    final name = p[0].trim();
    if (name.isEmpty || !seen.add(name)) continue;
    out.add(CpuSpec(
      name: name,
      key: _key(name),
      num: _num(name),
      cores: int.tryParse(p[1].trim()) ?? 0,
      threads: int.tryParse(p[2].trim()) ?? 0,
      score: double.tryParse(p[3].trim()) ?? 0,
      igpu: p.length > 4 ? p[4].trim() : '',
      pop: p.length > 5 ? (int.tryParse(p[5].trim()) ?? 0) : 0,
    ));
  }
  return out;
}

List<GpuSpec> _parseGpus(String raw) {
  final seen = <String>{};
  final out = <GpuSpec>[];
  for (final line in raw.trim().split('\n')) {
    final p = line.split('|');
    if (p.length < 3) continue;
    final name = p[0].trim();
    if (name.isEmpty || !seen.add(name)) continue;
    out.add(GpuSpec(
      name: name,
      key: _key(name),
      num: _num(name),
      score: double.tryParse(p[1].trim()) ?? 0,
      vram: int.tryParse(p[2].trim()) ?? 0,
      pop: p.length > 3 ? (int.tryParse(p[3].trim()) ?? 0) : 0,
    ));
  }
  return out;
}

final List<CpuSpec> kCpus = _parseCpus(kCpuRaw);
final List<GpuSpec> kGpus = _parseGpus(kGpuRaw);

/// ---------------- 核显性能分 ----------------
const List<List<Object>> _igpuTable = [
  [r'890M', 75.0],
  [r'780M', 68.0],
  [r'760M', 58.0],
  [r'740M', 50.0],
  [r'680M', 60.0],
  [r'660M', 45.0],
  [r'610M', 25.0],
  [r'UHD\s*770', 37.0],
  [r'UHD\s*750', 34.0],
  [r'UHD\s*730', 31.0],
  [r'UHD\s*710', 20.0],
  [r'UHD\s*630', 25.0],
  [r'UHD\s*620', 22.0],
  [r'UHD\s*610', 15.0],
  [r'UHD\s*605', 14.0],
  [r'UHD\s*600', 12.0],
  [r'UHD\s*Graphics', 20.0],
  [r'HD\s*630', 22.0],
  [r'HD\s*620', 18.0],
  [r'HD\s*610', 14.0],
  [r'HD\s*530', 20.0],
  [r'HD\s*510', 12.0],
  [r'HD\s*4600', 18.0],
  [r'HD\s*4400', 16.0],
  [r'HD\s*4000', 14.0],
  [r'HD\s*3000', 11.0],
  [r'HD\s*2500', 12.0],
  [r'HD\s*2000', 10.0],
  [r'IRIS\s*XE', 48.0],
  [r'IRIS\s*PLUS', 40.0],
  [r'ARC\s*IGPU', 55.0],
  [r'VEGA\s*11', 36.0],
  [r'VEGA\s*10', 34.0],
  [r'VEGA\s*8', 32.0],
  [r'VEGA\s*7', 38.0],
  [r'VEGA\s*6', 24.0],
  [r'VEGA\s*3', 16.0],
  [r'VEGA', 30.0],
  [r'RADEON\s*GRAPHICS', 40.0],
];

double igpuScore(String name) {
  if (name.isEmpty) return 0;
  for (final row in _igpuTable) {
    if (RegExp(row[0] as String, caseSensitive: false).hasMatch(name)) return row[1] as double;
  }
  return 30;
}

/// ---------------- 模糊搜索 ----------------
int _cpuRank(CpuSpec c, String s, String num) {
  if (c.key == s) return 0;
  if (num.isNotEmpty && c.num == num) return 1;
  if (c.key.endsWith(s)) return 2;
  if (num.isNotEmpty && c.num.startsWith(num)) return 3;
  if (num.isNotEmpty && c.num.contains(num)) return 4;
  if (num.isNotEmpty && c.key.contains(num)) return 5;
  return 6;
}

List<CpuSpec> searchCpu(String q) {
  final s = _key(q);
  if (s.isEmpty) return const [];
  final num = RegExp(r'\d+').firstMatch(s)?.group(0) ?? '';
  final hit = kCpus.where((c) {
    if (c.key.contains(s)) return true;
    if (num.length >= 3 && (c.num.contains(num) || c.key.contains(num))) return true;
    return false;
  }).toList();
  hit.sort((a, b) {
    final r = _cpuRank(a, s, num).compareTo(_cpuRank(b, s, num));
    if (r != 0) return r;
    final p = b.pop.compareTo(a.pop);
    if (p != 0) return p;
    return a.name.length.compareTo(b.name.length);
  });
  return hit.take(8).toList();
}

int _gpuRank(GpuSpec g, String s, String num) {
  if (g.key == s) return 0;
  if (num.isNotEmpty && g.num == num) return 1;
  if (g.key.endsWith(s)) return 2;
  if (num.isNotEmpty && g.num.startsWith(num)) return 3;
  if (num.isNotEmpty && g.num.contains(num)) return 4;
  if (num.isNotEmpty && g.key.contains(num)) return 5;
  return 6;
}

List<GpuSpec> searchGpu(String q) {
  final s = _key(q);
  if (s.isEmpty) return const [];
  final num = RegExp(r'\d+').firstMatch(s)?.group(0) ?? '';
  final hit = kGpus.where((g) {
    if (g.pop <= 0) return false;
    if (g.key.contains(s)) return true;
    if (num.length >= 3 && (g.num.contains(num) || g.key.contains(num))) return true;
    return false;
  }).toList();
  hit.sort((a, b) {
    final r = _gpuRank(a, s, num).compareTo(_gpuRank(b, s, num));
    if (r != 0) return r;
    final p = b.pop.compareTo(a.pop);
    if (p != 0) return p;
    return a.name.length.compareTo(b.name.length);
  });
  return hit.take(8).toList();
}

CpuSpec? cpuByName(String name) {
  for (final c in kCpus) {
    if (c.name == name) return c;
  }
  return null;
}

GpuSpec? gpuByName(String name) {
  for (final g in kGpus) {
    if (g.name == name) return g;
  }
  return null;
}

/// ---------------- 游戏最低配置里的型号换算成同一把尺 ----------------
double? reqCpuScore(String reqCpu) {
  final up = _key(reqCpu);
  if (up.isEmpty) return null;
  final hit = kCpus.where((c) => up.contains(c.key)).map((c) => c.score).toList();
  if (hit.isNotEmpty) return hit.reduce((a, b) => a > b ? a : b);
  final num = RegExp(r'\d{3,5}').firstMatch(up)?.group(0) ?? '';
  final alt = kCpus.where((c) => c.num == num).map((c) => c.score).toList();
  if (alt.isNotEmpty) return alt.reduce((a, b) => a > b ? a : b);
  return null;
}

double? reqGpuScore(String reqGpu) {
  final up = _key(reqGpu);
  if (up.isEmpty) return null;
  final hit = kGpus.where((g) => g.pop > 0 && up.contains(g.key)).map((g) => g.score).toList();
  if (hit.isNotEmpty) return hit.reduce((a, b) => a > b ? a : b);
  final num = RegExp(r'\d{3,4}').firstMatch(up)?.group(0) ?? '';
  final alt = kGpus.where((g) => g.pop > 0 && g.num == num).map((g) => g.score).toList();
  if (alt.isNotEmpty) return alt.reduce((a, b) => a > b ? a : b);
  return null;
}

/// ---------------- 判定 ----------------
enum VerdictLevel { unfilled, none, ok, partial, fail }

class JudgeItem {
  final String label;
  final double ratio;
  final bool pass;
  JudgeItem(this.label, this.ratio) : pass = ratio >= 1.0;
}

class JudgeResult {
  final VerdictLevel level;
  final List<JudgeItem> items;
  final List<JudgeItem> bad;
  final List<JudgeItem> near;
  const JudgeResult(this.level, {this.items = const [], this.bad = const [], this.near = const []});
}

/// 显卡：核显与独显比性能，取更强的一块参与比较
({double score, String label})? _myGpu(HardwareConfig hw) {
  final d = hw.gpuScore ?? 0;
  final i = hw.cpuIgpuScore ?? 0;
  if (d <= 0 && i <= 0) return null;
  if (d >= i) {
    final g = gpuByName(hw.gpuName);
    return (score: d, label: g != null ? g.fullName : hw.gpuName);
  }
  return (score: i, label: '核显 ${hw.cpuIgpu}');
}

JudgeResult judgeConfig(HardwareConfig hw, PcReq? min) {
  if (min == null) return const JudgeResult(VerdictLevel.none);
  if (!hw.complete) return const JudgeResult(VerdictLevel.unfilled);
  final items = <JudgeItem>[];
  final cReq = reqCpuScore(min.cpu);
  if (cReq != null && (hw.cpuScore ?? 0) > 0) {
    items.add(JudgeItem('CPU', hw.cpuScore! / cReq));
  }
  final gReq = reqGpuScore(min.gpu);
  final g = _myGpu(hw);
  if (gReq != null && g != null) {
    items.add(JudgeItem('显卡', g.score / gReq));
  }
  final ram = int.tryParse(hw.ramGB) ?? 0;
  if (min.ram > 0 && ram > 0) {
    items.add(JudgeItem('内存', ram / min.ram));
  }
  if (items.isEmpty) return const JudgeResult(VerdictLevel.none);
  final bad = items.where((i) => i.ratio < 0.85).toList();
  final near = items.where((i) => !i.pass && i.ratio >= 0.85).toList();
  if (items.every((i) => i.pass)) return JudgeResult(VerdictLevel.ok, items: items);
  if (bad.isNotEmpty) return JudgeResult(VerdictLevel.fail, items: items, bad: bad, near: near);
  return JudgeResult(VerdictLevel.partial, items: items, near: near);
}
