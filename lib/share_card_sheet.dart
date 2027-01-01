import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'judge.dart';
import 'share_save.dart';

const Color _bg = Color(0xFF0B0D12);
const Color _panel = Color(0xFF141821);
const Color _panel2 = Color(0xFF1A1F2B);
const Color _line = Color(0xFF242B39);
const Color _txt = Color(0xFFEEF2F8);
const Color _dim = Color(0xFF8B95A8);
const Color _dim2 = Color(0xFF5F6A7D);
const Color _accent = Color(0xFF5B8CFF);
const Color _pos = Color(0xFF4FC08D);
const Color _amber = Color(0xFFF0B429);
const Color _neg = Color(0xFFE5895C);

/// 展示分享卡片弹窗：先预览卡片，再一键生成图片分享（或仅分享文字）。
Future<void> showShareCardDialog(BuildContext context, ShareCardData data) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ShareCardDialog(data: data),
  );
}

class ShareCardData {
  final String title;
  final String? titleZh;
  final String? imageUrl;
  final String status;
  final String? priceText;
  final String deadline;
  final String? steamPct;
  final String? steamDesc;
  final String? metaScore;
  final String pcText;
  final VerdictLevel? pcLevel;
  final String recLabel;
  final int recTier;
  final String conclusion;
  final String? consText;
  final String link;

  const ShareCardData({
    required this.title,
    this.titleZh,
    this.imageUrl,
    required this.status,
    this.priceText,
    required this.deadline,
    this.steamPct,
    this.steamDesc,
    this.metaScore,
    required this.pcText,
    this.pcLevel,
    required this.recLabel,
    required this.recTier,
    required this.conclusion,
    this.consText,
    required this.link,
  });

  Color get recColor {
    switch (recTier) {
      case 3:
        return const Color(0xFF35C08A);
      case 2:
        return _accent;
      case 1:
        return _amber;
      case 0:
        return _neg;
      default:
        return _dim;
    }
  }

  Color get pcColor {
    switch (pcLevel) {
      case VerdictLevel.ok:
        return _pos;
      case VerdictLevel.partial:
        return _amber;
      case VerdictLevel.fail:
        return _neg;
      default:
        return _dim;
    }
  }

  Color? get steamColor {
    final s = steamPct;
    if (s == null) return null;
    final v = int.tryParse(s.replaceAll('%', ''));
    if (v == null) return _dim;
    return v >= 80 ? _pos : (v >= 60 ? _amber : _neg);
  }

  Color? get metaColor {
    final s = metaScore;
    if (s == null) return null;
    final v = int.tryParse(s);
    if (v == null) return _dim;
    return v >= 80
        ? const Color(0xFF35C08A)
        : (v >= 60 ? _accent : const Color(0xFFE0A94A));
  }

  String get textShare {
    final buf = StringBuffer('Epic 限免：');
    if (titleZh != null && titleZh!.isNotEmpty) {
      buf.write('$titleZh（$title）');
    } else {
      buf.write(title);
    }
    if (steamPct != null) {
      buf.write('，Steam 好评率 $steamPct');
      if (steamDesc != null && steamDesc!.isNotEmpty) buf.write('（$steamDesc）');
    }
    if (metaScore != null) buf.write('，Metacritic $metaScore 分');
    buf.write('，$pcText');
    if (recLabel.isNotEmpty) buf.write('，$recLabel');
    if (deadline.isNotEmpty) buf.write('，$deadline');
    buf.write('\n$link');
    return buf.toString();
  }
}

class _ShareCardDialog extends StatefulWidget {
  final ShareCardData data;
  const _ShareCardDialog({required this.data});

  @override
  State<_ShareCardDialog> createState() => _ShareCardDialogState();
}

class _ShareCardDialogState extends State<_ShareCardDialog> {
  final GlobalKey _cardKey = GlobalKey();
  bool _busy = false;

  Future<void> _shareImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw Exception('卡片尚未准备好');
      final image = await boundary.toImage(pixelRatio: 2.2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw Exception('图片编码失败');
      final bytes = data.buffer.asUint8List();
      final safe = widget.data.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final ok = await sharePngBytes(
        bytes,
        'epic_free_${safe.isEmpty ? 'share' : safe}.png',
        widget.data.textShare,
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).maybePop();
      } else {
        await _fallbackCopy('当前环境不支持图片分享，已复制分享文案');
      }
    } catch (e) {
      debugPrint('share card image failed: $e');
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('分享卡片生成失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareText() async {
    if (_busy) return;
    try {
      await SharePlus.instance.share(ShareParams(text: widget.data.textShare));
    } catch (_) {
      await _fallbackCopy('已复制分享文案');
    }
  }

  Future<void> _fallbackCopy(String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.data.textShare));
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return Dialog(
      backgroundColor: _panel,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(key: _cardKey, child: _buildCard(d)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _busy ? null : _shareImage,
                      icon: _busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.ios_share, size: 16),
                      label: Text(_busy ? '生成中…' : '分享图片'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11)),
                        elevation: 0,
                        textStyle: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _shareText,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _line),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11)),
                    ),
                    child: const Text('仅分享文字',
                        style: TextStyle(fontSize: 12.5, color: _dim)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard(ShareCardData d) {
    final now = DateTime.now();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF171D29), _bg],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: d.recColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('EPIC 喜加一 · 每日速览',
                    style: TextStyle(
                        color: Color(0xFFA9B6CB),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8)),
              ),
              Text('${now.month}月${now.day}日',
                  style: const TextStyle(color: _dim2, fontSize: 10.5)),
            ],
          ),
          const SizedBox(height: 11),
          if (d.imageUrl != null && d.imageUrl!.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: d.imageUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: _panel2),
                  errorWidget: (_, __, ___) => Container(
                    color: _panel2,
                    alignment: Alignment.center,
                    child: const Icon(Icons.image_outlined, color: _dim2),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 11),
          Text(
            d.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: _txt, fontSize: 18, fontWeight: FontWeight.w800, height: 1.25),
          ),
          if (d.titleZh != null && d.titleZh!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(d.titleZh!,
                  style: const TextStyle(
                      color: Color(0xFFB9C4D6),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _chip(d.status, const Color(0xFF5FDC9E)),
              if (d.priceText != null) _chip(d.priceText!, _amber),
              _chip(d.pcText, d.pcColor),
              if (d.recLabel.isNotEmpty) _chip(d.recLabel, d.recColor),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: _metric(
                  'Steam 好评',
                  d.steamPct ?? '—',
                  d.steamColor ?? _dim2,
                  sub: d.steamDesc,
                ),
              ),
              Container(width: 1, height: 30, color: _line),
              Expanded(
                child: _metric('Metacritic', d.metaScore ?? '—',
                    d.metaColor ?? _dim2),
              ),
              Container(width: 1, height: 30, color: _line),
              Expanded(
                child: _metric('限时', d.deadline.isEmpty ? '—' : d.deadline,
                    _txt, small: true),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.045),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: _line),
            ),
            child: Text(
              d.conclusion,
              style: const TextStyle(
                  color: Color(0xFFD6DFEC), fontSize: 11.5, height: 1.55),
            ),
          ),
          if (d.consText != null && d.consText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('差评焦点：${d.consText}',
                style: const TextStyle(
                    color: Color(0xFFE8A884), fontSize: 10.8, height: 1.45)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text('数据来源：Steam / Metacritic · Epic 限免',
                    style: TextStyle(color: _dim2, fontSize: 9.5)),
              ),
              Text('${now.month}月${now.day}日',
                  style: const TextStyle(color: _dim2, fontSize: 9.5)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Text(text,
          style: TextStyle(
              color: color, fontSize: 10.8, fontWeight: FontWeight.w700)),
    );
  }

  Widget _metric(String label, String value, Color color,
      {String? sub, bool small = false}) {
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: small ? 11.5 : 16,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(color: _dim2, fontSize: 9.5, height: 1.2)),
        if (sub != null && sub.isNotEmpty)
          Text(sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color.withOpacity(0.85), fontSize: 9.5)),
      ],
    );
  }
}