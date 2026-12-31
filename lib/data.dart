/// 静态数据：游戏内容、硬件库、结论文案、离线快照
/// 硬件库字段：
///   CPU  name|cores|threads|score|igpu|pop
///   GPU  name|score|vram|pop
/// 性能分基准：i5-7500 / GTX 1060 = 100，仅用于和游戏最低配置比较，不是跑分。
library;

class PcReq {
  final String os;
  final String cpu;
  final int ram;
  final String gpu;
  final String? dx;
  final String? disk;
  const PcReq({required this.os, required this.cpu, required this.ram, required this.gpu, this.dx, this.disk});

  Map<String, dynamic> toJson() =>
      {'os': os, 'cpu': cpu, 'ram': ram, 'gpu': gpu, 'dx': dx, 'disk': disk};

  /// 从预计算 JSON 还原；三个核心项全空时返回 null，不造一行"未标注"糊弄。
  static PcReq? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final os = '${m['os'] ?? ''}'.trim();
    final cpu = '${m['cpu'] ?? ''}'.trim();
    final gpu = '${m['gpu'] ?? ''}'.trim();
    if (os.isEmpty && cpu.isEmpty && gpu.isEmpty) return null;
    final ramRaw = m['ram'];
    final ram = ramRaw is num ? ramRaw.toInt() : (int.tryParse('$ramRaw') ?? 0);
    String? opt(Object? v) {
      final s = '${v ?? ''}'.trim();
      return s.isEmpty ? null : s;
    }

    return PcReq(
      os: os.isEmpty ? 'Windows 10 64 位' : os,
      cpu: cpu.isEmpty ? '未标注' : cpu,
      ram: ram,
      gpu: gpu.isEmpty ? '未标注' : gpu,
      dx: opt(m['dx']),
      disk: opt(m['disk']),
    );
  }
}

class GameInfo {
  final String? titleZh;
  final String? video;
  final List<String> media;
  final String intro;
  final List<String> tags;
  final int? opencritic;
  final int? metacritic;
  final int? origPriceCNY;
  final String? steam;
  final List<String> pros;
  final List<String> cons;
  final PcReq? minReq;
  final PcReq? recReq;
  const GameInfo({
    this.titleZh,
    this.video,
    this.media = const [],
    this.intro = '',
    this.tags = const [],
    this.opencritic,
    this.metacritic,
    this.origPriceCNY,
    this.steam,
    this.pros = const [],
    this.cons = const [],
    this.minReq,
    this.recReq,
  });
}

const Map<String, GameInfo> kCurated = {
  'UNBEATABLE': GameInfo(
    titleZh: '无可阻挡',
    media: [
      'https://media.doubao.com/space/api/box/stream/download/all_by_mount_point/BU5ebCEK9oCHy3x0TzTcztQcnYf',
      'https://media.doubao.com/space/api/box/stream/download/all_by_mount_point/Zh5ybHnwGokVIhxqfHmcp5wOnIc',
      'https://media.doubao.com/space/api/box/stream/download/all_by_mount_point/OzACbK9ryoCWqYxvDD3cncvEnse',
      'https://media.doubao.com/space/api/box/stream/download/all_by_mount_point/XDMdbvC9Ho77W0xwgvycgFr0nLc',
      'https://media.doubao.com/space/api/box/stream/download/all_by_mount_point/ZIyib3ZB9o6SHlxioyPcRKJHnRs',
    ],
    intro: '粉发少女 Beat 组乐队反抗禁令，双键节奏打穿一切。',
    tags: ['音游', '节奏动作', '剧情冒险', '二次元'],
    opencritic: 75,
    metacritic: 71,
    origPriceCNY: 98,
    steam: 'https://store.steampowered.com/app/2240620/UNBEATABLE/',
    pros: ['画风吸睛', '音乐出彩', '节奏手感', '情绪饱满'],
    cons: ['叙事拖沓', '对话生硬', '探索偏多', '小 bug 多'],
    minReq: PcReq(
      os: 'Windows 10 64 位',
      cpu: 'Intel Core i5-7500',
      ram: 16,
      gpu: 'NVIDIA GeForce GTX 1060',
      dx: 'DirectX 11',
      disk: '35 GB',
    ),
    recReq: null,
  ),
};

/// 结论文案包：每次打开随机一套图标 + 每档随机一句
class VerdictPack {
  final String iconOk;
  final String iconNear;
  final String iconFail;
  final String iconNone;
  final List<String> ok;
  final List<String> near;
  final List<String> fail;
  final String none;
  const VerdictPack({
    required this.iconOk,
    required this.iconNear,
    required this.iconFail,
    required this.iconNone,
    required this.ok,
    required this.near,
    required this.fail,
    required this.none,
  });
}

const List<VerdictPack> kPacks = [
  VerdictPack(
    iconOk: '\u{1F680}', iconNear: '\u{1F9E0}', iconFail: '\u{1F972}', iconNone: '\u{1F64B}',
    ok: ['稳了！轻松拿捏～', '遥遥领先~', '我要打十个！！！'],
    near: ['咬牙打爆你！！！', '小小游戏，轻松拿捏~'],
    fail: ['啊~这个~这个~'],
    none: '填个配置，我告诉你稳不稳',
  ),
  VerdictPack(
    iconOk: '\u{1F4A5}', iconNear: '\u{1F624}', iconFail: '\u{1FAE5}', iconNone: '\u{1F440}',
    ok: ['爆杀！打它跟玩似的', '远远超越~', '不要嘲笑这个游戏~它已经很优秀了~'],
    near: ['能赢，画质给我拉满！！！'],
    fail: ['它有点凶… 但我不服！！！'],
    none: '配置填了吗？填了我才敢开口',
  ),
  VerdictPack(
    iconOk: '\u{1F425}', iconNear: '\u{1F423}', iconFail: '\u{1FAE7}', iconNone: '\u{1F37C}',
    ok: ['拿下！一点都不费力呀！', '领先超过250%~'],
    near: ['稳稳拿下，一点都不难！'],
    fail: ['它太凶啦~先打个半服~吧~'],
    none: '先喂我一点配置信息嘛',
  ),
  VerdictPack(
    iconOk: '\u{1F525}', iconNear: '\u{1F625}', iconFail: '\u{1FAE0}', iconNone: '\u{1F9E9}',
    ok: ['随便玩，丝滑得离谱', '我靠~这么好的游戏咋不早点告诉我~'],
    near: ['有点小喘，也要打服你！'],
    fail: ['呃~你这是恶意游戏！'],
    none: '三步填完，立刻给答案',
  ),
];

/// 桌面 + 移动 CPU 库
const String kCpuRaw = r'''
Celeron G3900|2|2|35|HD 530|8
Celeron G4900|2|2|45|UHD 610|8
Celeron G5905|2|2|55|UHD 610|10
Celeron G6900|2|2|95|UHD 710|10
Pentium G4400|2|2|40|HD 510|10
Pentium G4560|2|4|58|HD 610|45
Pentium G5400|2|4|62|UHD 610|15
Pentium G6400|2|4|68|UHD 610|12
Pentium G7400|2|4|105|UHD 710|12
i3-2100|2|4|38|HD 2000|8
i3-3220|2|4|48|HD 2500|10
i3-4130|2|4|58|HD 4400|12
i3-4170|2|4|62|HD 4400|12
i3-6100|2|4|75|HD 530|20
i3-7100|2|4|82|HD 630|22
i3-8100|4|4|100|UHD 630|46
i3-8350K|4|4|108|UHD 630|10
i3-9100|4|4|102|UHD 630|30
i3-9100F|4|4|100||34
i3-10100|4|8|108|UHD 630|60
i3-10100F|4|8|106||36
i3-10105|4|8|110|UHD 630|40
i3-10300|4|8|114|UHD 630|18
i3-12100|4|8|150|UHD 730|65
i3-12100F|4|8|150||58
i3-13100|4|8|155|UHD 730|45
i3-13100F|4|8|155||40
i3-14100|4|8|160|UHD 730|35
i3-14100F|4|8|160||32
i5-2400|4|4|50|HD 2000|8
i5-3470|4|4|62|HD 2500|10
i5-3570K|4|4|66|HD 4000|8
i5-4460|4|4|72|HD 4600|14
i5-4590|4|4|78|HD 4600|18
i5-4690K|4|4|82|HD 4600|12
i5-6400|4|4|80|HD 530|20
i5-6500|4|4|85|HD 530|38
i5-6600|4|4|90|HD 530|20
i5-6600K|4|4|92|HD 530|30
i5-7400|4|4|95|HD 630|40
i5-7500|4|4|100|HD 630|62
i5-7600K|4|4|105|HD 630|18
i5-8400|6|6|112|UHD 630|72
i5-8500|6|6|116|UHD 630|45
i5-8600K|6|6|130|UHD 630|28
i5-9400|6|6|122|UHD 630|40
i5-9400F|6|6|118||78
i5-9500|6|6|122|UHD 630|35
i5-9600K|6|6|128|UHD 630|55
i5-9600KF|6|6|128||20
i5-10400|6|12|130|UHD 630|86
i5-10400F|6|12|130||92
i5-10500|6|12|134|UHD 630|42
i5-10600K|6|12|145|UHD 630|46
i5-11400|6|12|142|UHD 730|60
i5-11400F|6|12|142||66
i5-11500|6|12|146|UHD 750|35
i5-11600K|6|12|160|UHD 750|40
i5-12400|6|12|166|UHD 730|96
i5-12400F|6|12|166||99
i5-12500|6|12|172|UHD 770|46
i5-12600K|10|16|198|UHD 770|70
i5-12600KF|10|16|198||60
i5-13400|10|16|186|UHD 730|86
i5-13400F|10|16|186||91
i5-13500|14|20|200|UHD 770|55
i5-13600K|14|20|228|UHD 770|76
i5-13600KF|14|20|228||70
i5-14400|10|16|190|UHD 730|76
i5-14400F|10|16|190||81
i5-14500|14|20|206|UHD 770|46
i5-14600K|14|20|240|UHD 770|62
i5-14600KF|14|20|240||56
i7-2600|4|8|62|HD 2000|8
i7-3770|4|8|78|HD 4000|10
i7-4770|4|8|90|HD 4600|14
i7-4790|4|8|95|HD 4600|18
i7-4790K|4|8|105|HD 4600|20
i7-6700|4|8|108|HD 530|30
i7-6700K|4|8|112|HD 530|36
i7-7700|4|8|116|HD 630|32
i7-7700K|4|8|120|HD 630|42
i7-8700|6|12|136|UHD 630|45
i7-8700K|6|12|140|UHD 630|52
i7-9700|8|8|144|UHD 630|40
i7-9700K|8|8|148|UHD 630|46
i7-10700|8|16|156|UHD 630|44
i7-10700K|8|16|162|UHD 630|46
i7-11700|8|16|166|UHD 750|35
i7-11700K|8|16|172|UHD 750|42
i7-12700|12|20|204|UHD 770|48
i7-12700K|12|20|214|UHD 770|62
i7-12700KF|12|20|214||50
i7-13700|16|24|236|UHD 770|44
i7-13700K|16|24|246|UHD 770|66
i7-13700KF|16|24|246||56
i7-14700|20|28|250|UHD 770|40
i7-14700K|20|28|258|UHD 770|56
i7-14700KF|20|28|258||50
i9-9900|8|16|150|UHD 630|20
i9-9900K|8|16|155|UHD 630|42
i9-10850K|10|20|170|UHD 630|30
i9-10900K|10|20|175|UHD 630|36
i9-11900K|8|16|180|UHD 750|28
i9-12900K|16|24|232|UHD 770|46
i9-12900KF|16|24|232||36
i9-13900K|24|32|272|UHD 770|52
i9-13900KF|24|32|272||40
i9-14900K|24|32|282|UHD 770|46
i9-14900KF|24|32|282||38
i3-7100U|2|4|62|HD 620|15
i3-1115G4|2|4|78|Iris Xe|40
i3-1215U|6|8|112|UHD 730|46
i5-7200U|2|4|66|HD 620|20
i5-7300HQ|4|4|78|HD 630|25
i5-8250U|4|8|68|UHD 620|46
i5-8300H|4|8|105|UHD 630|25
i5-9300H|4|8|115|UHD 630|25
i5-10210U|4|8|74|UHD 620|46
i5-10300H|4|8|120|UHD 630|22
i5-1035G1|4|8|80|UHD 620|35
i5-1135G7|4|8|102|Iris Xe|62
i5-11300H|4|8|150|Iris Xe|15
i5-1155G7|4|8|106|Iris Xe|36
i5-1235U|10|12|122|Iris Xe|66
i5-1240P|12|16|150|Iris Xe|50
i5-12450H|8|12|152|UHD 730|56
i5-12500H|12|16|178|Iris Xe|62
i5-1340P|12|16|160|Iris Xe|45
i5-13500H|12|16|186|Iris Xe|62
i7-7500U|2|4|70|HD 620|12
i7-7700HQ|4|8|95|HD 630|20
i7-8550U|4|8|72|UHD 620|40
i7-8750H|6|12|125|UHD 630|28
i7-10510U|4|8|78|UHD 620|38
i7-1065G7|4|8|92|Iris Plus|32
i7-10750H|6|12|155|UHD 630|22
i7-1165G7|4|8|112|Iris Xe|50
i7-11800H|8|16|186|UHD 630|46
i7-1260P|12|16|168|Iris Xe|40
i7-12700H|14|20|208|Iris Xe|66
i7-1360P|12|16|175|Iris Xe|35
i7-13700H|14|20|218|Iris Xe|56
i7-12800HX|16|24|225|UHD 770|30
i9-11980HK|8|16|200|UHD 630|25
i9-12900HK|14|20|230|Iris Xe|30
i9-13900HX|24|32|262|UHD 770|36
Ultra 5 125H|14|18|190|Arc iGPU|42
Ultra 7 155H|16|22|215|Arc iGPU|46
Ultra 9 185H|16|22|228|Arc iGPU|28
Athlon 200GE|2|4|52|Vega 3|24
Athlon 220GE|2|4|55|Vega 3|8
Athlon 240GE|2|4|58|Vega 3|8
Athlon 3000G|2|4|62|Vega 3|26
Athlon X4 860K|4|4|45||8
FX-6300|6|6|62||10
FX-8350|8|8|78||12
R3-1200|4|4|88||15
R3-1300X|4|4|92||10
R3-2200G|4|4|90|Vega 8|25
R3-3100|4|8|140||20
R3-3200G|4|4|95|Vega 8|40
R3-3300X|4|8|150||15
R5-1600|6|12|105||30
R5-2600|6|12|118||46
R5-2600X|6|12|124||20
R5-3400G|4|8|110|Vega 11|20
R5-3600|6|12|145||72
R5-3600X|6|12|150||22
R5-4500|6|12|150||35
R5-4600G|6|12|155|Vega 7|15
R5-5500|6|12|162||46
R5-5600|6|12|168||93
R5-5600X|6|12|172||70
R5-5600G|6|12|160|Vega 7|66
R5-5600GT|6|12|170|Vega 7|20
R5-7500F|6|12|190||74
R5-7600|6|12|198|Radeon Graphics|56
R5-7600X|6|12|204|Radeon Graphics|46
R5-8400F|6|12|196||40
R5-8500G|6|12|184|Radeon 740M|46
R5-8600G|6|12|192|Radeon 760M|40
R5-9600X|6|12|246|Radeon Graphics|34
R7-1700|8|16|120||35
R7-2700|8|16|130||20
R7-2700X|8|16|134||40
R7-3700X|8|16|158||66
R7-3800X|8|16|162||15
R7-5700G|8|16|185|Vega 8|40
R7-5700X|8|16|178||60
R7-5700X3D|8|16|205||45
R7-5800|8|16|180||10
R7-5800X|8|16|182||72
R7-5800X3D|8|16|200||66
R7-7700|8|16|208|Radeon Graphics|50
R7-7700X|8|16|214|Radeon Graphics|45
R7-7800X3D|8|16|240|Radeon Graphics|78
R7-8700G|8|16|212|Radeon 780M|40
R7-9700X|8|16|246|Radeon Graphics|50
R7-9800X3D|8|16|290|Radeon Graphics|44
R9-3900X|12|24|190||40
R9-5900|12|24|198||8
R9-5900X|12|24|202||50
R9-5950X|16|32|220||35
R9-7900X|12|24|240|Radeon Graphics|38
R9-7950X|16|32|262|Radeon Graphics|42
R9-9900X|12|24|270|Radeon Graphics|30
R9-9950X|16|32|290|Radeon Graphics|32
R3-3200U|2|4|55|Vega 3|15
R5-3500U|4|8|72|Vega 8|50
R5-3550H|4|8|88|Vega 8|12
R5-4500U|6|6|88|Vega 6|46
R5-4600H|6|12|145|Vega 6|25
R5-5500U|6|12|95|Vega 7|50
R5-5600U|6|12|112|Vega 7|46
R5-5600H|6|12|168|Vega 7|30
R5-6600U|6|12|128|Radeon 660M|35
R5-7530U|6|12|118|Vega 7|40
R5-7640U|6|12|150|Radeon 760M|30
R5-8645HS|6|12|175|Radeon 760M|28
R7-3750H|4|8|95|Vega 10|10
R7-4800U|8|16|120|Vega 7|35
R7-4800H|8|16|170|Vega 7|30
R7-5800U|8|16|132|Vega 8|40
R7-5800H|8|16|165|Vega 8|60
R7-6800H|8|16|178|Radeon 680M|44
R7-7735H|8|16|182|Radeon 680M|46
R7-7840HS|8|16|205|Radeon 780M|48
R7-8845HS|8|16|212|Radeon 780M|42
R9-5900HX|8|16|185|Vega 8|30
R9-6900HX|8|16|192|Radeon 680M|25
R9-7945HX|16|32|260|Radeon 610M|28
R9-8945HS|8|16|220|Radeon 780M|25
i5-2500K|4|4|58|HD 3000|10
i7-2600K|4|8|66|HD 3000|10
i5-3550|4|4|64|HD 2500|8
i7-3770K|4|8|82|HD 4000|10
i5-4570|4|4|74|HD 4600|14
i5-4670K|4|4|80|HD 4600|12
i7-4770K|4|8|98|HD 4600|14
i5-7600|4|4|100|HD 630|16
i5-8600|6|6|126|UHD 630|14
i5-9600|6|6|126|UHD 630|14
i5-9500F|6|6|120||16
i7-9700F|8|8|144||18
i7-10700F|8|16|156||30
i9-10900F|10|20|175||14
i7-11700F|8|16|166||16
i9-11900F|8|16|180||12
i5-12490F|6|12|172||60
i7-12700F|12|20|204||34
i9-12900|16|24|230|UHD 770|14
i5-13490F|10|16|192||45
i7-13790F|16|24|244||12
i9-13900|24|32|268|UHD 770|18
i9-14900|24|32|278|UHD 770|16
Ultra 7 265K|20|20|270|Arc iGPU|20
Ultra 9 285K|24|24|290|Arc iGPU|16
N100|4|4|55|UHD Graphics|40
N5105|4|4|45|UHD 605|16
J4125|4|4|38|UHD 600|14
R3-4100|4|8|130||16
R7-1700X|8|16|124||10
R7-1800X|8|16|130||8
R5-9600|6|12|240|Radeon Graphics|20
R9-7950X3D|16|32|265|Radeon Graphics|14
''';

/// 桌面 + 移动 显卡库（含同型号不同显存版本）
const String kGpuRaw = r'''
GeForce 210|4|1|10
GT 610|5|1|12
GT 630|8|2|12
GT 640|12|2|12
GT 710|8|2|42
GT 720|9|2|10
GT 730|16|2|46
GT 740|22|2|16
GT 1030|32|2|56
GTX 550 Ti|18|1|8
GTX 560|24|1|8
GTX 650|26|2|15
GTX 650 Ti|34|2|12
GTX 660|40|2|20
GTX 660 Ti|45|2|10
GTX 670|52|2|8
GTX 680|58|2|8
GTX 750|40|2|26
GTX 750 Ti|52|2|62
GTX 760|58|2|18
GTX 770|68|2|12
GTX 780|78|3|10
GTX 780 Ti|85|3|8
GTX 950|62|2|20
GTX 960|72|2|45
GTX 970|88|4|40
GTX 980|105|4|20
GTX 980 Ti|118|6|14
GTX 1050|70|2|50
GTX 1050 Ti|80|4|74
GTX 1060 3G|88|3|66
GTX 1060 5G|96|5|30
GTX 1060 6G|100|6|96
GTX 1070|118|8|56
GTX 1070 Ti|126|8|20
GTX 1080|132|8|46
GTX 1080 Ti|150|11|36
GTX 1630|76|4|26
GTX 1650|95|4|94
GTX 1650 Super|110|4|56
GTX 1660|126|6|60
GTX 1660 Super|132|6|74
GTX 1660 Ti|136|6|56
RTX 2060|146|6|80
RTX 2060 12G|152|12|30
RTX 2060 Super|158|8|42
RTX 2070|162|8|36
RTX 2070 Super|172|8|32
RTX 2080|185|8|28
RTX 2080 Super|190|8|18
RTX 2080 Ti|200|11|25
RTX 3050 6G|120|6|42
RTX 3050 8G|136|8|88
RTX 3060 8G|168|8|70
RTX 3060 12G|176|12|97
RTX 3060 Ti|196|8|66
RTX 3070|214|8|64
RTX 3070 Ti|222|8|30
RTX 3080|246|10|50
RTX 3080 Ti|262|12|20
RTX 3090|280|24|22
RTX 4060|206|8|99
RTX 4060 Ti 8G|222|8|72
RTX 4060 Ti 16G|224|16|46
RTX 4070|252|12|64
RTX 4070 Super|268|12|50
RTX 4070 Ti|280|12|36
RTX 4070 Ti Super|285|16|25
RTX 4080|296|16|28
RTX 4080 Super|305|16|22
RTX 4090|340|24|32
RTX 5060|226|8|90
RTX 5060 Ti 8G|250|8|56
RTX 5060 Ti 16G|252|16|40
RTX 5070|278|12|56
RTX 5070 Ti|300|16|36
RTX 5080|326|16|30
RTX 5090|380|32|25
RTX 2050 Laptop|105|4|46
GTX 1650 Laptop|85|4|60
GTX 1660 Ti Laptop|120|6|35
RTX 3050 Laptop|120|4|62
RTX 3060 Laptop|160|6|74
RTX 3070 Laptop|180|8|38
RTX 4060 Laptop|190|8|82
RTX 4070 Laptop|210|8|48
RTX 4080 Laptop|240|12|28
RTX 4090 Laptop|270|16|22
RTX 5070 Laptop|262|8|30
RX 460|48|4|16
RX 470|68|4|10
RX 480|78|8|12
RX 550|40|4|26
RX 560|55|4|20
RX 570|78|4|30
RX 580|86|8|46
RX 590|92|8|15
RX 5500 XT|105|8|28
RX 5600 XT|120|6|25
RX 5700|128|8|22
RX 5700 XT|140|8|30
RX 6500 XT|135|4|58
RX 6600|166|8|80
RX 6600 XT|176|8|46
RX 6650 XT|182|8|40
RX 6700 10G|190|10|20
RX 6700 XT|196|12|46
RX 6750 GRE 12G|200|12|26
RX 6750 XT|204|12|36
RX 6800|225|16|25
RX 6800 XT|240|16|22
RX 6900 XT|255|16|18
RX 7600|188|8|66
RX 7600 XT|196|16|32
RX 7700 XT|232|12|38
RX 7800 XT|252|16|46
RX 7900 GRE|270|16|28
RX 7900 XT|300|20|30
RX 7900 XTX|320|24|25
RX 9070|285|16|35
RX 9070 XT|305|16|40
RX 6600M|140|8|25
RX 7600M|170|8|20
Arc A380|110|6|30
Arc A580|150|8|20
Arc A750|176|8|32
Arc A770|196|16|28
Arc B570|185|10|25
Arc B580|202|12|36
UHD 630|25|0|0
UHD 730|31|0|0
UHD 770|37|0|0
Iris Xe|48|0|0
Vega 7|38|0|0
Vega 8|32|0|0
Radeon 740M|50|0|0
Radeon 760M|58|0|0
Radeon 780M|68|0|0
Radeon 890M|75|0|0
GT 710 1G|7|1|20
GT 730 4G|16|4|18
GT 1030 4G|33|4|20
GTX 750 Ti 4G|53|4|18
GTX 760 4G|59|4|10
GTX 770 4G|69|4|8
GTX 780 6G|79|6|6
GTX 960 4G|73|4|20
GTX 1050 3G|76|3|24
RTX 2060 Laptop|140|6|20
RTX 3080 12G|250|12|16
RTX 3090 Ti|290|24|10
RTX 5050|185|8|40
RX 470 8G|69|8|8
RX 480 4G|77|4|8
RX 550 2G|39|2|14
RX 560 2G|54|2|10
RX 570 8G|79|8|18
RX 580 4G|84|4|30
RX 580 2048SP 8G|82|8|22
RX 5500 XT 4G|103|4|12
RX 6500 XT 8G|136|8|16
RX 6750 GRE 10G|196|10|30
RX 6950 XT|265|16|14
RX Vega 56|98|8|10
RX Vega 64|108|8|10
Radeon VII|150|16|8
Arc A770 8G|194|8|14
RX 9060 XT 8G|228|8|30
RX 9060 XT 16G|230|16|26
''';

/// Epic 免费游戏接口（原生 App 无跨域限制，可直接请求）
const String kEpicApi = 'https://store-site-backend-static-ipv4.ak.epicgames.com/freeGamesPromotions?locale=zh-CN&country=CN&allowCountries=CN';
const String kEpicStore = 'https://store.epicgames.com/zh-CN/free-games';

/// 离线快照（首次打开或断网时先渲染这一份）
const String kSnapshotJson = r'''
{"data":{"Catalog":{"searchStore":{"elements":[{"title":"Mystery Game 12 - Holiday Sale 2026","productSlug":"[]","urlSlug":"holidaysale-mysterygame12-2026","keyImages":[{"type":"OfferImageTall","url":"https://cdn1.epicgames.com/offer/d5241c76f178492ea1540fce45616757/free-games-teaser-1200x1600_1200x1600-a148525911534c89b68b79a95df09121"},{"type":"OfferImageWide","url":"https://cdn1.epicgames.com/offer/d5241c76f178492ea1540fce45616757/free-games-teaser-2560x1440_2560x1440-22f2e717cf57489bb6d4ec544532dcf5"},{"type":"DieselStoreFrontWide","url":"https://cdn1.epicgames.com/offer/d5241c76f178492ea1540fce45616757/free-games-teaser-2560x1440_2560x1440-b1e1c0417119453faf655c6040909c25"},{"type":"VaultClosed","url":"https://cdn1.epicgames.com/offer/d5241c76f178492ea1540fce45616757/free-games-teaser-2560x1440_2560x1440-2a6ef856b44a4833ab7363fe5789f471"}],"promotions":{"promotionalOffers":[],"upcomingPromotionalOffers":[{"promotionalOffers":[{"startDate":"2026-12-27T16:00:00.000Z","endDate":"2026-12-28T16:00:00.000Z"}]}]}},{"title":"UNBEATABLE","productSlug":"unbeatable-e0ea49","urlSlug":"holidaysale-mysterygame11-2026","keyImages":[{"type":"OfferImageTall","url":"https://cdn1.epicgames.com/spt-assets/d87816d1c9bf4a348d604fe9e0eadf4e/unbeatable-1engi.jpg"},{"type":"OfferImageWide","url":"https://cdn1.epicgames.com/spt-assets/d87816d1c9bf4a348d604fe9e0eadf4e/unbeatable-1cwd2.jpg"},{"type":"DieselStoreFrontWide","url":"https://cdn1.epicgames.com/spt-assets/d87816d1c9bf4a348d604fe9e0eadf4e/unbeatable-1cwd2.jpg"},{"type":"VaultClosed","url":"https://cdn1.epicgames.com/offer/d5241c76f178492ea1540fce45616757/free-games-teaser-2560x1440_2560x1440-2a6ef856b44a4833ab7363fe5789f471"}],"promotions":{"promotionalOffers":[{"promotionalOffers":[{"startDate":"2026-12-26T16:00:00.000Z","endDate":"2026-12-27T16:00:00.000Z","discountSetting":{"discountType":"PERCENTAGE","discountPercentage":0}}]}],"upcomingPromotionalOffers":[]}}]}}}}
''';
