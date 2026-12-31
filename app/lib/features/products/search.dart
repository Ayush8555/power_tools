import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/scenes.dart';
import '../../core/widgets/product_card.dart';

/// Search (PRD 6.9): by code or name, 300 ms debounce, recent searches, exact code first (server ranks).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initial});
  final String? initial;
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final ctl = TextEditingController(text: widget.initial ?? '');
  late String q = (widget.initial ?? '').trim();
  Timer? t;

  @override
  void dispose() {
    t?.cancel();
    ctl.dispose();
    super.dispose();
  }

  void _changed(String v) {
    t?.cancel();
    t = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => q = v.trim());
    });
  }

  void _commit(String v) {
    ref.read(recentSearchesProvider.notifier).add(v);
    setState(() => q = v.trim());
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final recent = ref.watch(recentSearchesProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(LucideIcons.arrowLeft), onPressed: () => context.pop()),
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextField(
            controller: ctl,
            autofocus: widget.initial == null,
            textInputAction: TextInputAction.search,
            onChanged: _changed,
            onSubmitted: _commit,
            style: context.t.body(size: 15),
            decoration: InputDecoration(
              isDense: true,
              hintText: s.search_hint,
              fillColor: c.onPrimary,
              filled: true,
              prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted),
              suffixIcon: ctl.text.isEmpty
                  ? !canScan
                      ? null
                      : IconButton(icon: Icon(LucideIcons.scanLine, size: 18, color: c.text), tooltip: s.scan_title, onPressed: () => context.push('/scan'))
                  : IconButton(
                      icon: Icon(LucideIcons.x, size: 18, color: c.text),
                      onPressed: () => setState(() {
                            ctl.clear();
                            q = '';
                          })),
            ),
          ),
        ),
      ),
      body: q.length < 2
          ? ListView(padding: const EdgeInsets.all(Gap.side), children: [
              if (q.isNotEmpty) Text(s.type_2, style: context.t.label),
              if (recent.isNotEmpty) ...[
                Row(children: [
                  Expanded(child: Text(s.recent, style: context.t.body(weight: FontWeight.w700))),
                  TextButton(onPressed: () => ref.read(recentSearchesProvider.notifier).clear(), child: Text(s.clear)),
                ]),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final r in recent)
                    ActionChip(
                      avatar: const Icon(LucideIcons.history, size: 15),
                      label: Text(r),
                      onPressed: () {
                        ctl.text = r;
                        _commit(r);
                      },
                    ),
                ]),
              ],
              if (q.isEmpty) ...[
                const SizedBox(height: 30),
                const SizedBox(height: 170, child: _IdleArt()),
                const SizedBox(height: 10),
                Text(s.search_idle, textAlign: TextAlign.center, style: context.t.body(size: 15, weight: FontWeight.w600, color: c.text2)),
              ],
            ])
          : PagedProducts(
              key: ValueKey(q),
              load: (page) {
                if (page == 0) ref.read(recentSearchesProvider.notifier).add(q);
                return ref.read(apiProvider).search(q, page: page);
              },
            ),
    );
  }
}

/// QR scan (PRD 6.9): label QR holds the product code (or a link ending with it).
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});
  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  final ctl = MobileScannerController(formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128], detectionSpeed: DetectionSpeed.noDuplicates);
  bool busy = false;
  bool torch = false;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  String _code(String raw) {
    final t = raw.trim();
    final m = RegExp(r'(?:code=|/p/|#)([A-Za-z0-9\-]+)\s*$').firstMatch(t);
    return m?.group(1) ?? t;
  }

  Future<void> _found(BarcodeCapture cap) async {
    if (busy) return;
    final raw = cap.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    busy = true;
    final code = _code(raw);
    try {
      final p = await ref.read(apiProvider).byCode(code);
      if (!mounted) return;
      if (p == null) {
        toast(context, context.s.not_found_code(code), error: true);
        await Future.delayed(const Duration(seconds: 2));
      } else {
        context.pushReplacement('/product/${p.id}');
        return;
      }
    } catch (_) {
      if (mounted) toast(context, context.s.error_generic, error: true);
    }
    busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: KAppBar(title: s.scan_title, actions: [
        BarIcon(
          icon: torch ? LucideIcons.flashlightOff : LucideIcons.flashlight,
          label: 'Torch',
          onTap: () {
            ctl.toggleTorch();
            setState(() => torch = !torch);
          },
        ),
      ]),
      body: Stack(children: [
        MobileScanner(
          controller: ctl,
          onDetect: _found,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(LucideIcons.cameraOff, color: Colors.white, size: 40),
                const SizedBox(height: 12),
                Text(s.camera_denied, textAlign: TextAlign.center, style: context.t.body(color: Colors.white)),
                const SizedBox(height: 12),
                Text(s.camera_reason, textAlign: TextAlign.center, style: context.t.body(size: 12.5, color: Colors.white70)),
              ]),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE8773F), width: 3), borderRadius: BorderRadius.circular(16)),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 40,
          child: Column(children: [
            Text(s.point_camera, textAlign: TextAlign.center, style: context.t.body(size: 15, weight: FontWeight.w600, color: Colors.white)),
            const SizedBox(height: 6),
            Text(s.camera_reason, textAlign: TextAlign.center, style: context.t.body(size: 12, color: Colors.white70)),
          ]),
        ),
      ]),
    );
  }
}

class _IdleArt extends StatelessWidget {
  const _IdleArt();
  @override
  Widget build(BuildContext context) => Scene.search();
}
