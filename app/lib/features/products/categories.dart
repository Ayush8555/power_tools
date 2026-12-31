import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data/models.dart';
import '../../core/state/providers.dart';
import '../../core/theme/screen_fit.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/product_card.dart';
import 'catalogue.dart';

/// Category tree: the copy saved on the phone shows at once (no waiting on every app open), the fresh one replaces it.
final categoryTreeProvider = StreamProvider<List<CategoryNode>>((ref) async* {
  final lang = ref.watch(langProvider);
  final key = 'cats_$lang';
  final raw = prefs.get(key) as String?;
  List<CategoryNode>? saved;
  if (raw != null) {
    try {
      saved = (jsonDecode(raw) as List).map((e) => CategoryNode(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {}
  }
  if (saved != null && saved.isNotEmpty) yield saved;
  try {
    final fresh = await ref.read(apiProvider).categoryTree(lang);
    unawaited(prefs.put(key, jsonEncode([for (final k in fresh) k.j])));
    yield fresh;
  } catch (e) {
    if (saved == null || saved.isEmpty) rethrow;
  }
});

/// Products tab: the four main categories as big tiles.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(categoryTreeProvider);
    final cart = ref.watch(cartCountProvider);
    final c = context.c;
    return Scaffold(
      appBar: KAppBar(title: context.s.categories, actions: [
        BarIcon(icon: LucideIcons.search, label: context.s.search_here, onTap: () => context.push('/search')),
        if (canScan) BarIcon(icon: LucideIcons.scanLine, label: context.s.scan_title, onTap: () => context.push('/scan')),
        BarIcon(icon: LucideIcons.shoppingCart, label: context.s.nav_cart, badge: cart, onTap: () => context.go('/cart')),
      ]),
      body: tree.when(
        loading: () => Skeleton(
          child: GridView.count(
            crossAxisCount: 2,
            padding: const EdgeInsets.all(16),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: List.generate(4, (_) => const Bone(r: 10)),
          ),
        ),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(categoryTreeProvider)),
        data: (cats) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(categoryTreeProvider),
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: gridColumns(MediaQuery.sizeOf(context).width - 32, 170, max: 4), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .9),
            itemCount: cats.length,
            itemBuilder: (_, i) {
              final k = cats[i];
              return Appear(index: i, child: KCard(
                padding: const EdgeInsets.all(10),
                onTap: () => context.push('/category/${k.id}'),
                child: Column(children: [
                  Expanded(child: Stack(children: [
                    Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: context.c.tile, borderRadius: BorderRadius.circular(Radii.card)))),
                    Positioned.fill(child: Floaty(phase: i, child: TileImage(k.image, padding: 14, memWidth: 500))),
                  ])),
                  const SizedBox(height: 10),
                  Text(headingCase(context, k.name),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.section.copyWith(fontSize: 16)),
                  Text('${k.subcategories.length} ${context.s.categories.toLowerCase()}', style: context.t.label),
                  const SizedBox(height: 2),
                ]),
              ));
            },
          ),
        ),
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 72),
        child: DownloadFab(title: context.s.all),
      ),
      backgroundColor: c.bg,
    );
  }
}

/// Category screen (PRD 6.6): subcategories in a left rail, products (or 3rd-level groups) on the right, search on top.
class CategoryProductsScreen extends ConsumerStatefulWidget {
  const CategoryProductsScreen({super.key, required this.categoryId, this.subId});
  final String categoryId;
  final String? subId;
  @override
  ConsumerState<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends ConsumerState<CategoryProductsScreen> {
  String? sub; // selected subcategory in the rail
  String? child; // selected 3rd-level group
  String q = '';
  Timer? debounce;
  final search = TextEditingController();
  final listKey = GlobalKey<PagedProductsState>();

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  (CategoryNode?, CategoryNode?) _find(List<CategoryNode> cats) {
    for (final k in cats) {
      if (k.id == widget.categoryId && widget.subId == null) return (k, null);
      for (final s in k.subcategories) {
        if (s.id == widget.subId || s.children.any((ch) => ch.id == widget.subId)) return (k, s);
      }
    }
    return (null, null);
  }

  @override
  Widget build(BuildContext context) {
    final tree = ref.watch(categoryTreeProvider);
    final c = context.c;
    final cart = ref.watch(cartCountProvider);
    return tree.when(
      loading: () => const Scaffold(appBar: KAppBar(title: ''), body: Padding(padding: EdgeInsets.all(16), child: ProductRowSkeleton())),
      error: (_, _) => Scaffold(appBar: const KAppBar(title: ''), body: ErrorRetry(onRetry: () => ref.invalidate(categoryTreeProvider))),
      data: (cats) {
        final (cat0, s0) = _find(cats);
        final cat = cat0 ?? cats.firstWhere((k) => k.subcategories.any((s) => s.id == s0?.id), orElse: () => cats.first);
        final subs = cat.subcategories;
        sub ??= s0?.id ?? (subs.isNotEmpty ? subs.first.id : null);
        if (child == null && widget.subId != null && s0 != null && s0.children.any((ch) => ch.id == widget.subId)) child = widget.subId;
        final selected = subs.where((s) => s.id == sub).firstOrNull;
        final hasChildren = (selected?.children.isNotEmpty ?? false) && child == null && q.isEmpty;
        final productSub = child ?? sub;
        return Scaffold(
          backgroundColor: c.bg,
          appBar: KAppBar(title: cat.name, actions: [
            if (canScan) BarIcon(icon: LucideIcons.scanLine, label: context.s.scan_title, onTap: () => context.push('/scan')),
            BarIcon(icon: LucideIcons.shoppingCart, label: context.s.nav_cart, badge: cart, onTap: () => context.go('/cart')),
          ]),
          body: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // left rail
            Container(
              width: 92,
              color: c.surface,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 90),
                itemCount: subs.length,
                itemBuilder: (_, i) {
                  final s = subs[i];
                  final on = s.id == sub;
                  return Semantics(
                    selected: on,
                    button: true,
                    child: InkWell(
                      onTap: () => setState(() {
                        sub = s.id;
                        child = null;
                      }),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 10, 6, 10),
                        decoration: BoxDecoration(
                          color: on ? c.bg : null,
                          border: Border(left: BorderSide(color: on ? c.accentStrong : Colors.transparent, width: 3)),
                        ),
                        child: Column(children: [
                          TileImage(s.image, size: 56, padding: 5),
                          const SizedBox(height: 6),
                          Text(s.name.toUpperCase(),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.t.body(size: 10.5, weight: on ? FontWeight.w800 : FontWeight.w600, color: on ? c.text : c.text2)
                                  .copyWith(height: 1.15)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
            // right side
            Expanded(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    controller: search,
                    textInputAction: TextInputAction.search,
                    onChanged: (v) {
                      debounce?.cancel();
                      debounce = Timer(const Duration(milliseconds: 300), () => setState(() => q = v.trim()));
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: context.s.search_here,
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      suffixIcon: q.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(LucideIcons.x, size: 18),
                              onPressed: () => setState(() {
                                    search.clear();
                                    q = '';
                                  })),
                    ),
                  ),
                ),
                if (child != null && selected != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Row(children: [
                      ActionChip(
                        avatar: const Icon(LucideIcons.arrowLeft, size: 16),
                        label: Text(selected.name),
                        onPressed: () => setState(() => child = null),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(selected.children.firstWhere((x) => x.id == child, orElse: () => selected).name,
                            overflow: TextOverflow.ellipsis, style: context.t.body(weight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                Expanded(
                  child: productSub == null
                      ? EmptyState(art: Art.noData(context), title: context.s.no_data)
                      : hasChildren
                          ? _ChildGrid(selected!, onPick: (id) => setState(() => child = id))
                          : PagedProducts(
                              key: ValueKey('$productSub|$q'),
                              cacheKey: 'sub|$productSub|$q',
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                              load: (page) => ref.read(apiProvider).subcategoryProducts(productSub, q: q.isEmpty ? null : q, page: page),
                            ),
                ),
              ]),
            ),
          ]),
          floatingActionButton: DownloadFab(title: selected?.name ?? cat.name, categoryId: cat.id, subcategoryId: productSub),
        );
      },
    );
  }
}

/// 3rd level (e.g. Garden Spares → Saw Chains, Guide Bars): a grid of groups.
class _ChildGrid extends StatelessWidget {
  const _ChildGrid(this.parent, {required this.onPick});
  final CategoryNode parent;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) {
    final kids = parent.children;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: gridColumns(MediaQuery.sizeOf(context).width - 24, 160, max: 4), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .92),
      itemCount: kids.length + 1,
      itemBuilder: (_, i) {
        final k = i < kids.length ? kids[i] : null;
        return KCard(
          padding: const EdgeInsets.all(8),
          onTap: () => onPick(k?.id ?? parent.id),
          child: Column(children: [
            Expanded(child: TileImage(k?.image ?? parent.image, padding: 10)),
            const SizedBox(height: 8),
            Text((k?.name ?? context.s.all).toUpperCase(),
                textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.productName.copyWith(fontSize: 12)),
          ]),
        );
      },
    );
  }
}

/// "View All" of a home section.
class SectionScreen extends ConsumerWidget {
  const SectionScreen({super.key, required this.sectionKey, required this.title});
  final String sectionKey, title;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: KAppBar(title: title, actions: [
        BarIcon(icon: LucideIcons.shoppingCart, label: context.s.nav_cart, badge: ref.watch(cartCountProvider), onTap: () => context.go('/cart')),
      ]),
      body: PagedProducts(cacheKey: 'sec|$sectionKey', load: (page) => ref.read(apiProvider).section(sectionKey, page: page)),
    );
  }
}

/// Buy Spares (PRD 6.8): spare parts linked to one machine.
class SparesScreen extends ConsumerWidget {
  const SparesScreen({super.key, required this.machineId, this.title});
  final String machineId;
  final String? title;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: KAppBar(title: context.s.spare_parts, actions: [
        BarIcon(icon: LucideIcons.shoppingCart, label: context.s.nav_cart, badge: ref.watch(cartCountProvider), onTap: () => context.go('/cart')),
      ]),
      body: PagedProducts(
        header: title == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(title!.toUpperCase(), style: context.t.productName.copyWith(fontSize: 14, color: context.c.text2)),
              ),
        cacheKey: 'spares|$machineId',
        load: (page) async => page == 0 ? ref.read(apiProvider).spares(machineId) : <Product>[],
      ),
    );
  }
}
