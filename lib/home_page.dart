import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';
import 'enrich_store.dart';
import 'epic_service.dart';
import 'judge.dart';
import 'state.dart';
import 'steam_service.dart';

const Color kBg = Color(0xFF0B0D12);
const Color kPanel = Color(0xFF141821);
const Color kPanel2 = Color(0xFF1A1F2B);
const Color kLine = Color(0xFF242B39);
const Color kTxt = Color(0xFFEEF2F8);
const Color kDim = Color(0xFF8B95A8);
const Color kDim2 = Color(0xFF5F6A7D);
const Color kAccent = Color(0xFF5B8CFF);
const Color kGreen = Color(0xFF2FBF7F);
const Color kAmber = Color(0xFFF0B429);
const Color kPos = Color(0xFF4FC08D);
const Color kNeg = Color(0xFFE5895C);

Color scoreColor(int? v) {
  if (v == null) return kDim2;
  if (v >= 80) return const Color(0xFF35C08A);
  if (v >= 60) return const Color(0xFF5B8CFF);
  return const Color(0xFFE0A94A);
}

String? scoreMark(int? v) {
  if (v == null) return null;
  if (v >= 80) return '优秀';
  if (v >= 60) return '良好';
  return '偏低';
}

class HomePage extends StatefulWidget {
  final AppState state;
  const HomePage({super.key, required this.state});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  FreeFeed feed = const FreeFeed();
  bool _loading = true;
  final Map<String, GameInfo> _enriched = {};
  final Set<String> _pending = {};
  final Set<String> _done = {};
  EnrichStore _store = EnrichStore.empty();
  Set<String> _claimed = {};
  bool _histExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_onState);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.removeListener(_onState);
    super.dispose();
  }

  /// 从后台回到前台时：重新拉一次限免列表和远程预计算数据（图片 / 中文名 / 配置可能已补齐）
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      _checkStoreUpdate();
    }
  }

  Future<void> _checkStoreUpdate() async {
    final fresh = await _store.checkUpdate();
    if (fresh != null && mounted) setState(() => _store = fresh);
  }

  Future<void> _loadClaimed() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final l = sp.getStringList('efn_claimed') ?? const [];
      if (!mounted) return;
      setState(() => _claimed = l.toSet());
    } catch (_) {}
  }

  Future<void> _toggleClaimed(String title) async {
    setState(() {
      if (!_claimed.remove(title)) _claimed.add(title);
    });
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList('efn_claimed', _claimed.toList());
    } catch (_) {}
  }

  Future<void> _share(FreeGame g, String? titleZh, int? pct, String? desc) async {
    final name = (titleZh != null && titleZh.isNotEmpty) ? '$titleZh（${g.title}）' : g.title;
    final buf = StringBuffer('Epic 限免：$name');
    if (pct != null) {
      buf.write('，Steam 好评率 $pct%${(desc != null && desc.isNotEmpty) ? '（$desc）' : ''}');
    }
    if (g.end != null) buf.write('，${_fmt(g.end)} 截止');
    buf.write('\n${g.url}');
    try {
      await SharePlus.instance.share(ShareParams(text: buf.toString()));
    } catch (_) {}
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  Future<void> _init() async {
    // 构建期预计算的数据：评分 / 好评率 / 口碑，先拿到再显示，不依赖实时网络
    final store = await EnrichStore.load();
    if (mounted) setState(() => _store = store);
    unawaited(_loadClaimed());
    // 打开时静默拉一次远程最新数据（不阻塞首屏；没更新或网络失败都不影响已有内容）
    unawaited(_checkStoreUpdate());
    // 先读最近一次成功的本地缓存，避免冷启动先空一下
    final cached = await loadCachedFeed();
    if (!mounted) return;
    setState(() => feed = cached.games.isNotEmpty ? cached : feedFromSnapshot());
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final f = await fetchFeed();
      if (!mounted) return;
      if (f.games.isNotEmpty) {
        await saveCachedFeed(f);
        setState(() => feed = f);
      } else {
        // 接口暂时返回空：保留当前已展示内容，不把好内容冲掉
        final snap = feedFromSnapshot();
        setState(() =>
            feed = feed.games.isNotEmpty ? feed : (snap.games.isNotEmpty ? snap : f));
      }
      _enrichAll();
    } catch (_) {
      if (!mounted) return;
      // 网络失败：不清空已有内容；本来就没内容才回退快照
      setState(() {
        if (feed.games.isEmpty) feed = feedFromSnapshot();
      });
      _enrichAll();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 对未收录进内置资料的在领游戏，从 Steam 实时补全详情
  void _enrichAll() {
    for (final g in feed.games) {
      if (g.upcoming || g.mystery) continue;
      if (kCurated.containsKey(g.title)) continue;
      if (_enriched.containsKey(g.title) || _pending.contains(g.title)) continue;
      _pending.add(g.title);
      final title = g.title;
      final img = g.img;
      SteamService.enrich(title, img).then((info) {
        _pending.remove(title);
        _done.add(title);
        if (!mounted) return;
        setState(() {
          if (info != null) _enriched[title] = info;
        });
      });
    }
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// 下一次换新的时间：取当前免费游戏里最早的结束时间；
  /// 没有的话取已知下一款游戏的开始时间。
  DateTime? _rotationTarget(FreeFeed f) {
    final now = DateTime.now();
    final cands = <DateTime>[];
    for (final g in f.games) {
      if (!g.upcoming && g.end != null && g.end!.isAfter(now)) cands.add(g.end!);
    }
    final ns = f.next?.start;
    if (ns != null && ns.isAfter(now)) cands.add(ns);
    if (cands.isEmpty) return null;
    cands.sort();
    return cands.first;
  }

  @override
  Widget build(BuildContext context) {
    final navH = 56 + MediaQuery.of(context).padding.bottom;
    final rotationAt = _rotationTarget(feed);
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            await _refresh();
            await _checkStoreUpdate();
          },
          color: kAccent,
          backgroundColor: kPanel,
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : feed.games.isEmpty
              ? ListView(
                  padding: EdgeInsets.fromLTRB(20, 80, 20, navH + 20),
                  children: [
                    Text('此刻没有正在免费的 Epic 游戏，下拉刷新再看看。',
                        style: TextStyle(color: kDim, fontSize: 14, height: 1.7)),
                  ],
                )
              : ListView(
                  padding: EdgeInsets.only(bottom: navH + 12),
                  children: [
                    _header(),
                    if (rotationAt != null) _CountdownBar(target: rotationAt),
                    for (var i = 0; i < feed.games.length; i++) ...[
                      if (i > 0) const Divider(color: kLine, height: 40, thickness: 1),
                      _gameBlock(feed.games[i], i),
                    ],
                    if (feed.next != null) _nextLine(feed.next!),
                    if (_store.history.isNotEmpty) _historySection(),
                    _footnote(),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: feed.live ? kGreen : kAmber,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: (feed.live ? kGreen : kAmber).withOpacity(0.8), blurRadius: 8)
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text('Epic 喜加一',
                style: TextStyle(color: kDim, fontSize: 13, letterSpacing: 0.6)),
          ]),
          Text(_today(), style: TextStyle(color: kDim2, fontSize: 12)),
        ],
      ),
    );
  }

  String _today() {
    final d = DateTime.now();
    return '${d.month}月${d.day}日';
  }

  Widget _gameBlock(FreeGame g, int index) {
    final c = kCurated[g.title] ?? _enriched[g.title];
    // 预计算数据兜底：实时抓取失败时评分 / 好评率 / 口碑仍能显示
    final pre = _store.forTitle(g.title);
    // 配置要求：实时 > 预计算 > 无
    final min = c?.minReq ?? pre?.minReq;
    final rec = c?.recReq ?? pre?.recReq;
    final metaScore = c?.metacritic ?? pre?.metacritic;
    final titleZh = c?.titleZh ?? pre?.titleZh;
    final pros = (c != null && c.pros.isNotEmpty) ? c.pros : (pre?.pros ?? const <String>[]);
    final cons = (c != null && c.cons.isNotEmpty) ? c.cons : (pre?.cons ?? const <String>[]);
    final ocScore = (c != null && c.opencritic != null) ? c.opencritic : pre?.ocScore;

    // 图片：Epic 自带的多种规格优先，Steam 剧照只作补充，去重后最多 6 张
    final media = <String>[];
    for (final u in g.images) {
      if (u.isNotEmpty && !media.contains(u)) media.add(u);
    }
    if (g.img.isNotEmpty && !media.contains(g.img)) media.add(g.img);
    for (final u in (c?.media ?? const <String>[])) {
      if (u.isNotEmpty && !media.contains(u)) media.add(u);
    }
    // 实时抓不到 Steam 时（比如刚换新的凌晨），用远程预计算里的宣传图 + 截图兜底
    for (final u in (pre?.media ?? const <String>[])) {
      if (u.isNotEmpty && !media.contains(u)) media.add(u);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Gallery(media: media.isEmpty ? [g.img] : media.take(6).toList(), title: g.title),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: TextSpan(
                  style: TextStyle(color: kTxt, fontSize: 25, fontWeight: FontWeight.w800, height: 1.28),
                  children: [
                    TextSpan(text: g.title),
                    if (titleZh != null && titleZh.isNotEmpty)
                      TextSpan(
                        text: '（$titleZh）',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFFC2CBDB)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 9,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (c?.origPriceCNY != null)
                    Text('原价 ¥${c!.origPriceCNY}',
                        style: TextStyle(color: kAmber, fontSize: 15, fontWeight: FontWeight.w700)),
                  _flag(g.upcoming),
                  Text(
                    g.upcoming
                        ? '${_fmt(g.start)} 开始'
                        : '${_fmt(g.end)} 结束 · ${_left(g.end)}',
                    style: TextStyle(color: kDim2, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            children: [
              if (c != null && (c.intro.isNotEmpty || c.tags.isNotEmpty)) _introRow(c),
              _scoreRow('Metacritic', '媒体加权均分', metaScore,
                  extra: ocScore != null ? 'OpenCritic 均分 $ocScore' : null),
              _reviewRow(pre?.reviewPct, pre?.reviewDesc, pre?.reviewCount,
                  recentPct: pre?.recentPct, recentDesc: pre?.recentDesc),
              if (pros.isNotEmpty) _keywordRow('👍', '好评', pros, true),
              if (cons.isNotEmpty) _keywordRow('👎', '差评', cons, false),
              if (min != null || rec != null)
                _reqBlock(g, min, rec)
              else if (pre != null && pre.configPending)
                _hintLine('配置资料补全中，下拉刷新试试')
              else if (c != null || (pre != null && _done.contains(g.title)))
                _hintLine('官方未标注配置要求')
              else if (_done.contains(g.title))
                _hintLine('配置资料获取失败，下拉刷新重试')
              else if (_pending.contains(g.title))
                _hintLine('正在获取配置要求…'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _open(g.url),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    elevation: 0,
                  ),
                  child: const Text('去 Epic 领取',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _toggleClaimed(g.title),
                      icon: Icon(
                        _claimed.contains(g.title)
                            ? Icons.check_circle
                            : Icons.check_circle_outline,
                        size: 16,
                        color: _claimed.contains(g.title) ? kGreen : kDim2,
                      ),
                      label: Text(
                        _claimed.contains(g.title) ? '已领取（仅本机记录）' : '标记为已领取',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: _claimed.contains(g.title) ? const Color(0xFF8EE0B8) : kDim),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                            color: _claimed.contains(g.title)
                                ? kGreen.withOpacity(0.5)
                                : kLine),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _share(g, titleZh, pre?.reviewPct, pre?.reviewDesc),
                    icon: const Icon(Icons.share_outlined, size: 15, color: kDim),
                    label: const Text('分享', style: TextStyle(fontSize: 12.5, color: kDim)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: kLine),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('会在手机的默认浏览器里打开 Epic 官网页面，登录后点「获取」即可。',
                  style: TextStyle(color: kDim2, fontSize: 11, height: 1.7)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _flag(bool upcoming) {
    final color = upcoming ? const Color(0xFFB39BFF) : const Color(0xFF5FDC9E);
    final bg = upcoming ? const Color(0x29A855F7) : const Color(0x242FBF7F);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(upcoming ? '即将免费' : '限时免费',
          style: TextStyle(color: color, fontSize: 11.5)),
    );
  }

  Widget _introRow(GameInfo? c) {
    final intro = (c?.intro.isNotEmpty ?? false) ? c!.intro : '';
    final tags = (c?.tags ?? const <String>[]).take(4).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kLine)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (intro.isNotEmpty) ...[
            const SizedBox(height: 13),
            Text(intro, style: const TextStyle(color: Color(0xFFDFE6F2), fontSize: 15, height: 1.65)),
          ],
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: tags
                  .map((t) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: kPanel2,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: kLine),
                        ),
                        child: Text(t, style: TextStyle(color: const Color(0xFFB9C4D6), fontSize: 11.5)),
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _hintLine(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(text, style: TextStyle(color: kDim2, fontSize: 12.5)),
      ),
    );
  }

  Widget _scoreRow(String label, String src, int? value, {String? extra}) {
    final color = scoreColor(value);
    final mark = scoreMark(value);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kLine)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: TextStyle(color: kTxt, fontSize: 13.5, height: 1.25)),
                      Text(src, style: TextStyle(color: kDim2, fontSize: 10.5, height: 1.2)),
                      if (extra != null)
                        Text(extra,
                            style: TextStyle(color: kDim2, fontSize: 10.5, height: 1.3)),
                    ],
                  ),
                ),
                Text(
                  value == null ? '无评分' : '$value',
                  style: TextStyle(
                    color: color,
                    fontSize: value == null ? 13 : 22,
                    fontWeight: value == null ? FontWeight.w500 : FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 7,
                      color: const Color(0xFF1B2231),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: value == null ? 0.0 : (value.clamp(0, 100) / 100).toDouble(),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [color.withOpacity(0.45), color]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (mark != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(mark,
                        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _sameReq(PcReq a, PcReq b) =>
      a.os == b.os &&
      a.cpu == b.cpu &&
      a.ram == b.ram &&
      a.gpu == b.gpu &&
      a.dx == b.dx &&
      a.disk == b.disk;

  String _fmtCount(int n) {
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)} 万';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }

  /// Steam 玩家好评率：数值来自构建期预计算，拿不到就弱化显示，绝不臆造。
  /// recentPct / recentDesc 是商店页「最近评测」区块（近 30 天），没有就不显示。
  Widget _reviewRow(int? pct, String? desc, int? count, {int? recentPct, String? recentDesc}) {
    final ok = pct != null;
    final color = !ok ? kDim2 : (pct >= 80 ? kPos : (pct >= 60 ? kAmber : kNeg));
    final mark = desc ?? (ok ? (pct >= 80 ? '特别好评' : (pct >= 60 ? '褒贬不一' : '多半差评')) : null);
    final recentColor = recentPct == null
        ? kDim2
        : (recentPct >= 80 ? kPos : (recentPct >= 60 ? kAmber : kNeg));
    final recentText = (recentPct != null || (recentDesc != null && recentDesc.isNotEmpty))
        ? '最近评测：${recentDesc ?? ''}${recentPct != null ? ' $recentPct%' : ''}'
        : null;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kLine)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 132,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Steam', style: TextStyle(color: kTxt, fontSize: 13.5, height: 1.25)),
                          Text(count != null ? '玩家好评率 · ${_fmtCount(count)} 篇' : '玩家好评率',
                              style: TextStyle(color: kDim2, fontSize: 10.5, height: 1.2)),
                        ],
                      ),
                    ),
                    Text(
                      ok ? '$pct%' : '暂无',
                      style: TextStyle(
                        color: color,
                        fontSize: ok ? 20 : 13,
                        fontWeight: ok ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          height: 7,
                          color: const Color(0xFF1B2231),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: ok ? (pct.clamp(0, 100) / 100).toDouble() : 0.0,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [color.withOpacity(0.45), color]),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (ok && mark != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(mark,
                            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (recentText != null)
            Padding(
              padding: const EdgeInsets.only(top: 7, left: 0),
              child: Text(recentText,
                  style: TextStyle(color: recentColor, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }

  Widget _keywordRow(String icon, String label, List<String> words, bool positive) {
    final color = positive ? kPos : kNeg;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kLine)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 47,
            child: Row(
              children: [
                Text(icon, style: const TextStyle(fontSize: 15)),
                Text(label, style: TextStyle(color: color, fontSize: 11.5)),
              ],
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: words.take(4).map((w) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.11),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: color.withOpacity(0.24)),
                  ),
                  child: Text(w,
                      style: TextStyle(
                        color: positive ? const Color(0xFF6FD0A2) : const Color(0xFFE8A884),
                        fontSize: 12,
                      )),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reqBlock(FreeGame g, PcReq? min, PcReq? rec) {
    final judge = widget.state.judgeResult(min);
    final pack = widget.state.pack;

    String icon = pack.iconNone;
    String text = pack.none;
    String? detail;
    Color color = const Color(0xFFA9B5C7);
    switch (judge.level) {
      case VerdictLevel.unfilled:
        icon = pack.iconNone;
        text = pack.none;
        detail = '（设置里选好 CPU / 内存 / 显卡）';
        color = const Color(0xFFA9B5C7);
        break;
      case VerdictLevel.none:
        icon = '🧩';
        text = '型号还没收录，这次先不判断';
        detail = null;
        color = const Color(0xFFA9B5C7);
        break;
      case VerdictLevel.ok:
        icon = pack.iconOk;
        text = widget.state.pickText('ok');
        detail = null;
        color = const Color(0xFF8EE0B8);
        break;
      case VerdictLevel.partial:
        icon = pack.iconNear;
        text = widget.state.pickText('near');
        detail = '（${judge.near.map((i) => i.label).join('、')} 差一点点）';
        color = const Color(0xFFF3CC74);
        break;
      case VerdictLevel.fail:
        icon = pack.iconFail;
        text = widget.state.pickText('fail');
        detail = '（${judge.bad.map((i) => i.label).join('、')} 低于最低要求）';
        color = const Color(0xFFF2A98C);
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: kLine)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(icon, style: const TextStyle(fontSize: 19, height: 1.35)),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(color: color, fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.55),
                    children: [
                      TextSpan(text: text),
                      if (detail != null)
                        TextSpan(
                          text: detail,
                          style: TextStyle(
                              color: kDim2, fontSize: 12, fontWeight: FontWeight.w400),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (rec != null) ...[
          if (min != null && !_sameReq(min, rec)) _reqItems('最低配置', min),
          _reqItems('推荐配置', rec),
        ] else if (min != null)
          _reqItems('最低配置', min),
      ],
    );
  }

  Widget _reqItems(String label, PcReq r) {
    final rows = <List<String>>[
      ['系统', r.os],
      ['CPU', r.cpu],
      ['内存', r.ram > 0 ? '${r.ram} GB' : '未标注'],
      ['显卡', r.gpu],
      if (r.dx != null) ['DirectX', r.dx!],
      if (r.disk != null) ['存储', r.disk!],
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(color: kDim, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4)),
          const SizedBox(height: 7),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                      width: 56,
                      child: Text(row[0], style: TextStyle(color: kDim2, fontSize: 12.5, height: 1.75))),
                  Expanded(
                      child: Text(row[1],
                          style: TextStyle(color: const Color(0xFFC2CBD9), fontSize: 12.5, height: 1.75))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _nextLine(FreeGame n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: kPanel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kLine),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text.rich(
                TextSpan(
                  style: TextStyle(color: kDim, fontSize: 12.5),
                  children: [
                    const TextSpan(text: '下一款：'),
                    TextSpan(
                        text: n.title,
                        style: const TextStyle(color: Color(0xFFC9D3E4), fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
            Text('${_fmt(n.start)} 开始', style: TextStyle(color: kDim, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }

  String _dataDate() {
    final d = DateTime.tryParse(_store.generatedAt)?.toLocal();
    if (d == null) return '';
    return '预计算数据更新于 ${d.month}月${d.day}日。';
  }

  Widget _historySection() {
    final all = _store.history;
    final show = _histExpanded ? all : all.take(6).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 26, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('往期喜加一',
                  style: TextStyle(color: kTxt, fontSize: 15, fontWeight: FontWeight.w700)),
              Text('共 ${all.length} 款 · 点条目去 Steam 看',
                  style: TextStyle(color: kDim2, fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 8),
          for (final h in show)
            InkWell(
              onTap: h.steamAppid == null
                  ? null
                  : () => _open('https://store.steampowered.com/app/${h.steamAppid}/'),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: kPanel,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kLine),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: const TextStyle(color: Color(0xFFC9D3E4), fontSize: 13),
                          children: [
                            TextSpan(text: h.title),
                            if (h.titleZh != null && h.titleZh!.isNotEmpty)
                              TextSpan(
                                  text: '（${h.titleZh}）',
                                  style: TextStyle(color: kDim, fontSize: 12)),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (h.metacritic != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text('MC ${h.metacritic}',
                            style: TextStyle(
                                color: scoreColor(h.metacritic),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    if (h.reviewPct != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text('好评 ${h.reviewPct}%',
                            style: TextStyle(
                                color: h.reviewPct! >= 80
                                    ? kPos
                                    : (h.reviewPct! >= 60 ? kAmber : kNeg),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
              ),
            ),
          if (all.length > 6)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => _histExpanded = !_histExpanded),
                child: Text(_histExpanded ? '收起' : '展开全部 ${all.length} 款',
                    style: TextStyle(color: kAccent, fontSize: 12.5)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _footnote() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Text(
        '媒体评分取 Metacritic；玩家好评率与最近评测取 Steam 商店页（简体中文评测口径），'
        '这些数据每天自动更新到 GitHub，App 打开 / 切回前台 / 下拉刷新时会自动拉取最新，没网时用手机缓存或包内数据。${_dataDate()}\n'
        '配置要求以 Epic / Steam 官方页面为准；最低与推荐配置相同时只显示一份。\n'
        '本应用不发送任何通知或推送，只在你打开时展示；免费状态${feed.live ? "来自 Epic 实时接口" : "暂取内置快照"}。',
        style: TextStyle(color: kDim2, fontSize: 11, height: 1.8),
      ),
    );
  }

  String _fmt(DateTime? d) {
    if (d == null) return '';
    final l = d.toLocal();
    return '${l.month}月${l.day}日 ${l.hour.toString().padLeft(2, "0")}:${l.minute.toString().padLeft(2, "0")}';
  }

  String _left(DateTime? d) {
    if (d == null) return '';
    final ms = d.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return '已结束';
    final h = ms ~/ 3600000;
    final m = (ms % 3600000) ~/ 60000;
    if (h >= 24) return '${h ~/ 24} 天 ${h % 24} 小时后截止';
    return '$h 小时 $m 分后截止';
  }
}

/// 图片轮播：自动 4.5 秒切换，可手动滑动、点击放大
class Gallery extends StatefulWidget {
  final List<String> media;
  final String title;
  const Gallery({super.key, required this.media, required this.title});

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  final PageController _pc = PageController();
  Timer? _timer;
  int _index = 0;
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (widget.media.length < 2) return;
    _timer = Timer.periodic(const Duration(milliseconds: 4500), (_) {
      if (!mounted || _paused || !_pc.hasClients) return;
      final next = (_index + 1) % widget.media.length;
      _pc.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.media.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          height: (MediaQuery.of(context).size.width - 32) * 9 / 16,
          child: PageView.builder(
            controller: _pc,
            itemCount: widget.media.length,
            onPageChanged: (i) {
              setState(() => _index = i);
              _paused = true;
              Future.delayed(const Duration(seconds: 8), () {
                if (mounted) _paused = false;
              });
            },
            itemBuilder: (context, i) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GestureDetector(
                  onTap: () => _zoom(widget.media[i]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(color: const Color(0xFF0E1219)),
                        RetryImage(widget.media[i]),
                        Positioned(
                          left: 10,
                          top: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.62),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withOpacity(0.14)),
                            ),
                            child: Text('${i + 1} / ${widget.media.length}',
                                style: const TextStyle(color: Color(0xFFDBE4F2), fontSize: 11)),
                          ),
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.55), shape: BoxShape.circle),
                            child: const Icon(Icons.open_in_full, size: 13, color: Color(0xFFCFD8E6)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.media.length, (i) {
            final on = i == _index;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: on ? 14 : 5,
              height: 5,
              decoration: BoxDecoration(
                color: on ? kAccent : const Color(0xFF31394A),
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }

  void _zoom(String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.94),
      builder: (context) => GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                child: Center(child: RetryImage(url, fit: BoxFit.contain)),
              ),
            ),
            Positioned(
              right: 16,
              top: 44,
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// 带磁盘缓存与失败自动重试的网络图片：第二次打开秒出，弱网失败后会自动再试两次
class RetryImage extends StatefulWidget {
  final String url;
  final BoxFit fit;
  const RetryImage(this.url, {super.key, this.fit = BoxFit.cover});

  @override
  State<RetryImage> createState() => _RetryImageState();
}

class _RetryImageState extends State<RetryImage> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      key: ValueKey('${widget.url}#$_attempt'),
      imageUrl: widget.url,
      fit: widget.fit,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (context, url) => Container(color: const Color(0xFF121722)),
      errorWidget: (context, url, error) {
        if (_attempt < 2) {
          Future.delayed(Duration(milliseconds: 800 * (_attempt + 1)), () {
            if (mounted) setState(() => _attempt++);
          });
        }
        return Container(
          color: const Color(0xFF121722),
          alignment: Alignment.center,
          child: _attempt >= 2
              ? Icon(Icons.image_not_supported_outlined, color: kDim2)
              : const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: kDim2),
                ),
        );
      },
    );
  }
}

/// 换新倒计时：目标时间来自 Epic 下一档促销的开始时间
class _CountdownBar extends StatefulWidget {
  final DateTime target;
  const _CountdownBar({required this.target});

  @override
  State<_CountdownBar> createState() => _CountdownBarState();
}

class _CountdownBarState extends State<_CountdownBar> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _fmtLeft(Duration d) {
    if (d.isNegative) return '即将换新';
    final days = d.inDays;
    final hours = d.inHours % 24;
    final mins = d.inMinutes % 60;
    if (days > 0) return '还有 $days 天 $hours 小时 $mins 分';
    if (hours > 0) return '还有 $hours 小时 $mins 分';
    return '还有 $mins 分钟';
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.target.difference(DateTime.now());
    final t = widget.target.toLocal();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: kAccent.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kAccent.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            const Text('⏳', style: TextStyle(fontSize: 14)),
            const SizedBox(width: 8),
            Expanded(
              child: Text('距下一次换新${_fmtLeft(left)}',
                  style: const TextStyle(
                      color: Color(0xFFA9C2FF), fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            Text(
              '${t.month}月${t.day}日 ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
              style: TextStyle(color: kDim2, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
