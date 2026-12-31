import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';
import 'enrich_store.dart';
import 'home_page.dart' show kAccent, kBg, kDim, kDim2, kLine, kPanel, kPanel2, kTxt;
import 'judge.dart';
import 'state.dart';

class SettingsPage extends StatefulWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _cpuCtrl;
  late final TextEditingController _gpuCtrl;
  late final TextEditingController _ramCtrl;
  List<CpuSpec> _cpuHits = const [];
  List<GpuSpec> _gpuHits = const [];
  EnrichStore _store = EnrichStore.empty();
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _cpuCtrl = TextEditingController(text: widget.state.hw.cpuName);
    _gpuCtrl = TextEditingController(text: widget.state.hw.gpuName);
    _ramCtrl = TextEditingController(text: widget.state.hw.ramGB);
    EnrichStore.load().then((s) {
      if (mounted) setState(() => _store = s);
    });
  }

  String _dataDate() {
    final d = DateTime.tryParse(_store.generatedAt)?.toLocal();
    if (d == null) return '暂无';
    return '${d.month}月${d.day}日 ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 13)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: kPanel2,
      duration: const Duration(seconds: 2),
    ));
  }

  Future<void> _checkData() async {
    if (_checking) return;
    setState(() => _checking = true);
    final fresh = await _store.checkUpdate();
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (fresh != null) _store = fresh;
    });
    if (fresh != null) {
      _toast('已更新到 ${_dataDate()} 的数据');
    } else if (_store.generatedAt.isEmpty) {
      _toast('暂时连不上数据源，稍后再试');
    } else {
      _toast('已是最新数据');
    }
  }

  Future<void> _clearImageCache() async {
    try {
      await DefaultCacheManager().emptyCache();
      _toast('图片缓存已清除');
    } catch (_) {
      _toast('清除失败，稍后再试');
    }
  }

  @override
  void dispose() {
    _cpuCtrl.dispose();
    _gpuCtrl.dispose();
    _ramCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEpic() async {
    await launchUrl(Uri.parse(kEpicStore), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final hw = widget.state.hw;
    final navH = 56 + MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, navH + 12),
          children: [
            _sectionTitle('打开 Epic 官网'),
            _safeBox(),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _openEpic,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  elevation: 0,
                ),
                child: const Text('Epic官网', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 26),
            _sectionTitle('电脑配置', trailing: hw.complete ? '已填完 · 可判断' : '三项填完才判断'),
            const SizedBox(height: 4),
            Text('输入数字就能搜，选中确认即可；选好自动保存。',
                style: TextStyle(color: kDim2, fontSize: 11.5, height: 1.75)),
            const SizedBox(height: 16),

            // 1 CPU
            _label('1 · CPU 型号'),
            _input(
              controller: _cpuCtrl,
              hint: '输入数字，如 12400 / 5600 / 200GE',
              onChanged: (v) {
                final s = v.trim();
                setState(() {
                  if (hw.cpuName != s) hw.clearCpu();
                  _cpuHits = s.isEmpty ? const [] : searchCpu(s);
                });
                widget.state.persist();
              },
            ),
            if (_cpuHits.isNotEmpty) _cpuPicker(hw),
            if (hw.cpuKey.isNotEmpty) _cpuPanel(hw),

            const SizedBox(height: 18),
            // 2 内存
            _label('2 · 内存容量（GB）'),
            Row(
              children: [8, 16, 32].map((v) {
                final on = hw.ramGB == '$v';
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: OutlinedButton(
                      onPressed: () {
                        _ramCtrl.text = '$v';
                        setState(() => hw.ramGB = '$v');
                        widget.state.persist();
                      },
                      style: OutlinedButton.styleFrom(
                        backgroundColor: on ? kAccent.withOpacity(0.14) : kPanel,
                        side: BorderSide(color: on ? kAccent.withOpacity(0.5) : kLine),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text('$v GB',
                          style: TextStyle(
                              color: on ? const Color(0xFFA9C2FF) : kDim,
                              fontSize: 13,
                              fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            _input(
              controller: _ramCtrl,
              hint: '其他容量直接填，如 24 / 64',
              keyboardType: TextInputType.number,
              onChanged: (v) {
                setState(() => hw.ramGB = v.trim());
                widget.state.persist();
              },
            ),
            if (hw.ramGB.isNotEmpty) _panel(title: '${hw.ramGB} GB 内存'),

            const SizedBox(height: 18),
            // 3 显卡
            _label('3 · 显卡型号'),
            _input(
              controller: _gpuCtrl,
              hint: '输入数字，如 5060 / 4060 / 750Ti',
              onChanged: (v) {
                final s = v.trim();
                setState(() {
                  if (hw.gpuName != s) hw.clearGpu();
                  _gpuHits = s.isEmpty ? const [] : searchGpu(s);
                });
                widget.state.persist();
              },
            ),
            if (_gpuHits.isNotEmpty) _gpuPicker(hw),
            if (hw.gpuKey.isNotEmpty) _gpuPanel(hw),
            if (hw.cpuIgpu.isNotEmpty) _igpuPanel(hw),

            const SizedBox(height: 26),
            _sectionTitle('判定基准说明'),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: kPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('性能分基准：i5-7500 = 100、GTX 1060 6G = 100（仅用于和游戏最低配置比较，不是跑分）。',
                      style: TextStyle(color: const Color(0xFFC9D3E4), fontSize: 12.5, height: 1.75)),
                  const SizedBox(height: 6),
                  Text('· 你的 CPU / 内存 / 显卡（或核显中较强的一块）分别除以游戏最低配置里对应硬件，得到比值。',
                      style: TextStyle(color: kDim2, fontSize: 12, height: 1.75)),
                  Text('· 各项比值都 ≥ 1.0：满足最低配置；有一项在 0.85–1.0 之间且没有更低项：勉强能跑；任一项 < 0.85：低于最低要求。',
                      style: TextStyle(color: kDim2, fontSize: 12, height: 1.75)),
                  Text('· 只与「最低配置」比较，不比较推荐配置；配置要求优先取 Epic 官方页，缺失时用 Steam 官方页兜底。',
                      style: TextStyle(color: kDim2, fontSize: 12, height: 1.75)),
                ],
              ),
            ),
            const SizedBox(height: 26),
            _sectionTitle('数据与缓存'),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: kPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('预计算数据更新于：${_dataDate()}',
                      style: TextStyle(color: const Color(0xFFC9D3E4), fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text('数据每天由 GitHub Actions 自动抓取并发布；App 打开、切回前台或下拉刷新时会自动拉取最新版本。',
                      style: TextStyle(color: kDim2, fontSize: 11.5, height: 1.7)),
                  if (_store.history.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text('往期档案已收录 ${_store.history.length} 款游戏。',
                        style: TextStyle(color: kDim2, fontSize: 11.5, height: 1.7)),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _checking ? null : _checkData,
                          icon: _checking
                              ? const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(strokeWidth: 1.6, color: kAccent),
                                )
                              : const Icon(Icons.refresh, size: 16, color: kAccent),
                          label: Text(_checking ? '检查中…' : '立即检查数据更新',
                              style: const TextStyle(fontSize: 12.5, color: kAccent)),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: kAccent.withOpacity(0.4)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _clearImageCache,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 16, color: kDim),
                        label: const Text('清图片缓存',
                            style: TextStyle(fontSize: 12.5, color: kDim)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: kLine),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            _sectionTitle('关于本应用'),
            Text(
              '· 不发送任何通知、推送、邮件，只在你打开时展示当天信息。\n'
              '· 不登录、不上传任何信息，配置与「已领取」打卡只存在这台设备本地。\n'
              '· 领取只打开 Epic 官网，领取动作由你本人完成。\n'
              '· 应用只申请联网权限；图片会缓存到本机以加快下次加载，可在上方一键清除。',
              style: TextStyle(color: kDim2, fontSize: 11.5, height: 1.9),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text, {String? trailing}) {
    return Row(
      children: [
        Text(text, style: TextStyle(color: kDim, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: trailing.startsWith('已填完') ? kGreenBg : kPanel2,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: trailing.startsWith('已填完') ? kGreenLine : kLine),
            ),
            child: Text(trailing,
                style: TextStyle(
                    color: trailing.startsWith('已填完') ? const Color(0xFF7FD8AB) : kDim2,
                    fontSize: 10.5,
                    letterSpacing: 0)),
          ),
        ],
      ],
    );
  }

  static const Color kGreenBg = Color(0x1A2FBF7F);
  static const Color kGreenLine = Color(0x4D2FBF7F);

  Widget _safeBox() {
    final lines = [
      ['🔒', '本应用不读取、不保存你的 Epic 账号和密码，也不替你点「获取」。'],
      ['🧭', '下方按钮会打开你手机的默认浏览器，直接跳到 Epic 官网免费游戏页。'],
      ['🙋', '登录、领取都由你本人在浏览器里完成；也可以平时就自己在默认浏览器里登录好，之后一键直达。'],
    ];
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0x122FBF7F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x3D2FBF7F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines.map((l) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l[0], style: const TextStyle(fontSize: 13)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(l[1],
                      style: const TextStyle(color: Color(0xFFB6C9BB), fontSize: 12.5, height: 1.75)),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: TextStyle(color: kDim, fontSize: 12.5)),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: keyboardType,
      inputFormatters: keyboardType == TextInputType.number
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      style: TextStyle(color: kTxt, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: kDim2, fontSize: 13.5),
        filled: true,
        fillColor: kPanel,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: kLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: kAccent),
        ),
      ),
    );
  }

  Widget _cpuPicker(HardwareConfig hw) {
    return _pickerBox(
      children: _cpuHits.map((c) {
        return _pickRow(
          title: c.fullName,
          meta: '${c.cores}核${c.threads}线程',
          onTap: () {
            hw.applyCpu(c);
            _cpuCtrl.text = c.name;
            setState(() => _cpuHits = const []);
            widget.state.persist();
          },
        );
      }).toList(),
    );
  }

  Widget _gpuPicker(HardwareConfig hw) {
    return _pickerBox(
      children: _gpuHits.map((g) {
        return _pickRow(
          title: g.fullName,
          meta: g.vram > 0 ? '${g.vram}GB' : '核显',
          onTap: () {
            hw.applyGpu(g);
            _gpuCtrl.text = g.name;
            setState(() => _gpuHits = const []);
            widget.state.persist();
          },
        );
      }).toList(),
    );
  }

  Widget _pickerBox({required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 250),
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kLine),
      ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i != children.length - 1) const Divider(height: 1, color: kLine),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pickRow({required String title, required String meta, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: kTxt, fontSize: 13.5, fontWeight: FontWeight.w500)),
            ),
            const SizedBox(width: 10),
            Text(meta, style: TextStyle(color: kDim2, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _cpuPanel(HardwareConfig hw) {
    final c = cpuByName(hw.cpuName);
    final sub = '${hw.cpuCores ?? c?.cores ?? 0} 核 ${hw.cpuThreads ?? c?.threads ?? 0} 线程'
        '${hw.cpuIgpu.isEmpty ? ' · 无核显' : ' · 核显 ${hw.cpuIgpu}'}';
    return _panel(title: c?.fullName ?? hw.cpuName, sub: sub);
  }

  Widget _gpuPanel(HardwareConfig hw) {
    final g = gpuByName(hw.gpuName);
    final sub = (hw.gpuVram ?? 0) > 0 ? '${hw.gpuVram} GB 显存' : '核显（共享内存）';
    return _panel(title: g?.fullName ?? hw.gpuName, sub: sub);
  }

  Widget _igpuPanel(HardwareConfig hw) {
    final sc = hw.cpuIgpuScore;
    final sub = '${sc != null ? "性能分 ${sc.toStringAsFixed(0)}（GTX 1060 = 100）" : ""}'
        '${hw.gpuName.isEmpty ? " · 不填独显就按它判断" : " · 已填独显时按两者更强的判断"}';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x14F0B429),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0x47F0B429)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('核显 · ${hw.cpuIgpu}',
              style: const TextStyle(color: Color(0xFFF3CF7D), fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(sub, style: const TextStyle(color: Color(0xFFC2B190), fontSize: 11.5, height: 1.6)),
        ],
      ),
    );
  }

  Widget _panel({required String title, String? sub}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kAccent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: kAccent.withOpacity(0.26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(color: Color(0xFFCFDCFF), fontSize: 14, fontWeight: FontWeight.w700)),
          if (sub != null) ...[
            const SizedBox(height: 3),
            Text(sub, style: const TextStyle(color: Color(0xFF9FB0C8), fontSize: 11.5, height: 1.6)),
          ],
        ],
      ),
    );
  }
}
