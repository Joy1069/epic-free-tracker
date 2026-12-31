import 'package:epic_free/data.dart';
import 'package:epic_free/judge.dart';
import 'package:epic_free/state.dart';
import 'package:flutter_test/flutter_test.dart';

HardwareConfig _hw({double cpu = 100, double gpu = 100, String ram = '16'}) {
  final h = HardwareConfig();
  h.cpuKey = 'TESTCPU';
  h.cpuName = 'TESTCPU';
  h.cpuScore = cpu;
  h.gpuKey = 'TESTGPU';
  h.gpuName = 'TESTGPU';
  h.gpuScore = gpu;
  h.ramGB = ram;
  return h;
}

const _min = PcReq(os: 'Windows 10', cpu: 'i5-7500', ram: 16, gpu: 'GTX 1060 6G');

void main() {
  test('最低配置为空时返回 none', () {
    expect(judgeConfig(_hw(), null).level, VerdictLevel.none);
  });

  test('配置没填完时返回 unfilled', () {
    expect(judgeConfig(HardwareConfig(), _min).level, VerdictLevel.unfilled);
  });

  test('正好达到最低配置 = 满足', () {
    final r = judgeConfig(_hw(), _min);
    expect(r.level, VerdictLevel.ok);
    expect(r.items.length, 3);
  });

  test('比值 0.9 = 勉强（partial）', () {
    final r = judgeConfig(_hw(cpu: 90), _min);
    expect(r.level, VerdictLevel.partial);
    expect(r.near.single.label, 'CPU');
  });

  test('比值 0.84 = 不满足（fail）', () {
    final r = judgeConfig(_hw(cpu: 84), _min);
    expect(r.level, VerdictLevel.fail);
    expect(r.bad.single.label, 'CPU');
  });

  test('内存不足直接 fail', () {
    expect(judgeConfig(_hw(ram: '8'), _min).level, VerdictLevel.fail);
  });

  test('基准分：i5-7500 与 GTX 1060 6G 都是 100', () {
    expect(reqCpuScore('Intel Core i5-7500'), 100);
    expect(reqGpuScore('GTX 1060 6G'), 100);
  });
}
