import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'judge.dart';

/// 用户填的电脑配置。三项填完（CPU + 内存 + 显卡或核显）才会给出结论。
class HardwareConfig {
  String cpuName;
  String cpuKey;
  double? cpuScore;
  int? cpuCores;
  int? cpuThreads;
  String cpuIgpu;
  double? cpuIgpuScore;
  String ramGB;
  String gpuName;
  String gpuKey;
  double? gpuScore;
  int? gpuVram;

  HardwareConfig({
    this.cpuName = '',
    this.cpuKey = '',
    this.cpuScore,
    this.cpuCores,
    this.cpuThreads,
    this.cpuIgpu = '',
    this.cpuIgpuScore,
    this.ramGB = '',
    this.gpuName = '',
    this.gpuKey = '',
    this.gpuScore,
    this.gpuVram,
  });

  bool get complete => cpuKey.isNotEmpty && ramGB.isNotEmpty && (gpuKey.isNotEmpty || cpuIgpu.isNotEmpty);

  void clearCpu() {
    cpuName = '';
    cpuKey = '';
    cpuScore = null;
    cpuCores = null;
    cpuThreads = null;
    cpuIgpu = '';
    cpuIgpuScore = null;
  }

  void clearGpu() {
    gpuName = '';
    gpuKey = '';
    gpuScore = null;
    gpuVram = null;
  }

  void applyCpu(CpuSpec c) {
    cpuName = c.name;
    cpuKey = c.key;
    cpuScore = c.score;
    cpuCores = c.cores;
    cpuThreads = c.threads;
    cpuIgpu = c.igpu;
    cpuIgpuScore = c.igpu.isEmpty ? null : igpuScore(c.igpu);
  }

  void applyGpu(GpuSpec g) {
    gpuName = g.name;
    gpuKey = g.key;
    gpuScore = g.score;
    gpuVram = g.vram;
  }
}

/// 全局状态：配置 + 本次打开的结论文案包
class AppState extends ChangeNotifier {
  final HardwareConfig hw = HardwareConfig();
  VerdictPack pack = kPacks[0];
  String _tOk = '';
  String _tNear = '';
  String _tFail = '';

  static String _pick(List<String> arr) => arr[DateTime.now().microsecondsSinceEpoch % arr.length];

  String pickText(String level) {
    if (level == 'ok') return _tOk;
    if (level == 'near') return _tNear;
    return _tFail;
  }

  JudgeResult judgeResult(PcReq? min) => judgeConfig(hw, min);

  static const _kCpu = 'efn_cpu';
  static const _kRam = 'efn_ram';
  static const _kGpu = 'efn_gpu';

  static Future<AppState> load() async {
    final st = AppState();
    st.pack = kPacks[DateTime.now().microsecondsSinceEpoch % kPacks.length];
    st._tOk = _pick(st.pack.ok);
    st._tNear = _pick(st.pack.near);
    st._tFail = _pick(st.pack.fail);
    try {
      final sp = await SharedPreferences.getInstance();
      final cpu = sp.getString(_kCpu) ?? '';
      final ram = sp.getString(_kRam) ?? '';
      final gpu = sp.getString(_kGpu) ?? '';
      if (cpu.isNotEmpty) {
        final c = cpuByName(cpu);
        if (c != null) st.hw.applyCpu(c);
      }
      if (gpu.isNotEmpty) {
        final g = gpuByName(gpu);
        if (g != null) st.hw.applyGpu(g);
      }
      st.hw.ramGB = ram;
    } catch (_) {
      // 本地存储不可用时直接用空配置，不影响使用
    }
    return st;
  }

  Future<void> persist() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (hw.cpuName.isEmpty) {
        await sp.remove(_kCpu);
      } else {
        await sp.setString(_kCpu, hw.cpuName);
      }
      if (hw.ramGB.isEmpty) {
        await sp.remove(_kRam);
      } else {
        await sp.setString(_kRam, hw.ramGB);
      }
      if (hw.gpuName.isEmpty) {
        await sp.remove(_kGpu);
      } else {
        await sp.setString(_kGpu, hw.gpuName);
      }
    } catch (_) {}
    notifyListeners();
  }
}
