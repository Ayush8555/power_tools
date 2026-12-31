import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdfx/pdfx.dart';
import 'package:printing/printing.dart';

import '../../core/data/media.dart';
import '../../core/data/models.dart';
import '../../core/env.dart';
import '../../core/services/pdfs.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/basics.dart';
import 'categories.dart';

/// Round download button on product lists (as in the reference flow).
class DownloadFab extends ConsumerWidget {
  const DownloadFab({super.key, required this.title, this.categoryId, this.subcategoryId});
  final String title;
  final String? categoryId, subcategoryId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return FloatingActionButton(
      heroTag: 'dl-$title',
      tooltip: context.s.dl_catalogue,
      backgroundColor: c.accentStrong,
      foregroundColor: const Color(0xFFFFFFFF),
      shape: const CircleBorder(),
      onPressed: () => showDownloadCatalogue(context, ref, title: title, categoryId: categoryId, subcategoryId: subcategoryId),
      child: const Icon(LucideIcons.download),
    );
  }
}

/// "Download Catalogue!" dialog (PRD 6.10): without price / with price / with margin price.
Future<void> showDownloadCatalogue(BuildContext context, WidgetRef ref, {required String title, String? categoryId, String? subcategoryId}) {
  return showDialog(
    context: context,
    builder: (_) => _DownloadDialog(title: title, categoryId: categoryId, subcategoryId: subcategoryId),
  );
}

class _DownloadDialog extends ConsumerStatefulWidget {
  const _DownloadDialog({required this.title, this.categoryId, this.subcategoryId});
  final String title;
  final String? categoryId, subcategoryId;
  @override
  ConsumerState<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends ConsumerState<_DownloadDialog> {
  String mode = 'none';
  double? progress;

  Future<List<Product>> _all() async {
    final api = ref.read(apiProvider);
    Future<List<Product>> sub(String id) async {
      final out = <Product>[];
      for (var page = 0;; page++) {
        final r = await api.subcategoryProducts(id, page: page);
        out.addAll(r);
        if (r.length < 20) break;
      }
      return out;
    }

    if (widget.subcategoryId != null) return sub(widget.subcategoryId!);
    // listened to while it loads: Riverpod pauses a provider nobody listens to, and its future would never finish
    // (Download from Home before the Products tab was ever opened)
    final hold = ref.listenManual(categoryTreeProvider, (_, _) {});
    final List<CategoryNode> tree;
    try {
      tree = await ref.read(categoryTreeProvider.future);
    } finally {
      hold.close();
    }
    final cats = widget.categoryId == null ? tree : tree.where((k) => k.id == widget.categoryId);
    final out = <Product>[];
    for (final k in cats) {
      for (final s in k.subcategories) {
        out.addAll(await sub(s.id));
      }
    }
    final seen = <String>{};
    return out.where((p) => seen.add(p.id)).toList();
  }

  Future<void> _go() async {
    final s = context.s;
    setState(() => progress = 0.02);
    try {
      final settings = ref.read(homeProvider).value?.settings ?? await ref.read(apiProvider).publicSettings();
      final shop = (settings['shop_name'] as String?) ?? Env.brand;
      final margin = numOfSetting(settings['catalogue_margin_pct'], 15);
      final products = await _all();
      if (products.isEmpty) {
        if (mounted) toast(context, s.no_data);
        return;
      }
      final footer = [settings['address'], settings['support_phone']].whereType<String>().where((e) => e.isNotEmpty).join(' · ');
      final bytes = await Pdfs.catalogue(
        products: products,
        shop: shop,
        title: widget.title,
        mode: mode,
        marginPct: margin,
        footer: footer,
        progress: (v) => mounted ? setState(() => progress = v) : null,
      );
      // the file name says which prices are inside, so a dealer doesn't share the wrong one
      const kind = {'none': 'No_price', 'price': 'With_price', 'margin': 'With_margin_price'};
      final name = '${shop.replaceAll(' ', '_')}_${widget.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}_${kind[mode] ?? mode}.pdf';
      if (mounted) Navigator.pop(context);
      await Printing.sharePdf(bytes: bytes, filename: name);
    } catch (_) {
      if (mounted) {
        toast(context, s.error_generic, error: true);
        setState(() => progress = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final opts = [('none', s.dl_no_price), ('price', s.dl_price), ('margin', s.dl_margin)];
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      title: Row(children: [
        Expanded(child: Text(s.dl_catalogue)),
        IconButton(onPressed: progress == null ? () => Navigator.pop(context) : null, icon: const Icon(LucideIcons.circleX), tooltip: s.close),
      ]),
      content: progress != null
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress, color: c.accentStrong, backgroundColor: c.surface2),
              const SizedBox(height: 12),
              Text(s.preparing, style: context.t.body(color: c.text2)),
            ])
          : RadioGroup<String>(
              groupValue: mode,
              onChanged: (v) => setState(() => mode = v ?? 'none'),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(widget.title.toUpperCase(), style: context.t.productName.copyWith(color: c.text2)),
                const SizedBox(height: 6),
                for (final (k, label) in opts)
                  RadioListTile<String>(value: k, title: Text(label), contentPadding: EdgeInsets.zero, dense: true),
              ]),
            ),
      actions: [
        if (progress == null)
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _go, icon: const Icon(LucideIcons.download, size: 18), label: Text(s.dl_now))),
      ],
    );
  }
}

num numOfSetting(dynamic v, num fallback) => v is num ? v : (num.tryParse('$v') ?? fallback);

/// Admin-uploaded PDF catalogues, shown inside the app with zoom and page numbers.
class CatalogueViewer extends StatefulWidget {
  const CatalogueViewer({super.key, required this.url, required this.title});
  final String url, title;
  @override
  State<CatalogueViewer> createState() => _CatalogueViewerState();
}

class _CatalogueViewerState extends State<CatalogueViewer> {
  PdfControllerPinch? ctl;
  Uint8List? bytes;
  bool failed = false;
  int page = 1, pages = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => failed = false);
    try {
      final r = await http.get(Uri.parse(mediaUrl(widget.url)!));
      if (r.statusCode != 200) throw Exception();
      bytes = r.bodyBytes;
      setState(() => ctl = PdfControllerPinch(document: PdfDocument.openData(r.bodyBytes)));
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: KAppBar(title: widget.title.isEmpty ? context.s.catalog : widget.title, actions: [
        if (bytes != null)
          BarIcon(
            icon: LucideIcons.share2,
            label: context.s.share,
            onTap: () => Printing.sharePdf(bytes: bytes!, filename: '${widget.title.replaceAll(' ', '_')}.pdf'),
          ),
      ]),
      body: failed
          ? ErrorRetry(onRetry: _load)
          : ctl == null
              ? const Center(child: CircularProgressIndicator())
              : Stack(children: [
                  PdfViewPinch(
                    controller: ctl!,
                    backgroundDecoration: BoxDecoration(color: c.surface2),
                    onDocumentLoaded: (d) => setState(() => pages = d.pagesCount),
                    onPageChanged: (p) => setState(() => page = p),
                  ),
                  if (pages > 0)
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(20)),
                        child: Text('$page / $pages', style: context.t.body(size: 12, weight: FontWeight.w700, color: c.onPrimary)),
                      ),
                    ),
                ]),
    );
  }
}
