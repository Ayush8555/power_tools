import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data/models.dart';
import '../../core/services/push.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/format.dart';
import '../../core/widgets/basics.dart';

final notificationsProvider = FutureProvider.autoDispose<List<AppNotification>>((ref) => ref.read(apiProvider).notifications(ref.watch(langProvider)));

/// Notifications (PRD 6.16): Today / Earlier, unread marked, Mark all read.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  IconData _icon(String type) => switch (type) {
        'order' => LucideIcons.package,
        'stock' => LucideIcons.packageCheck,
        'offer' => LucideIcons.badgePercent,
        'reminder' => LucideIcons.bellRing,
        'account' => LucideIcons.userCheck,
        _ => LucideIcons.messageSquare,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    final async = ref.watch(notificationsProvider);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: KAppBar(title: s.notifications, actions: [
        if ((async.value ?? const []).any((n) => !n.isRead))
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.onPrimary),
            onPressed: () async {
              await ref.read(apiProvider).markRead();
              ref.read(unreadProvider.notifier).set(0);
              ref.invalidate(notificationsProvider);
            },
            child: Text(s.mark_all_read),
          ),
      ]),
      body: async.when(
        loading: () => Skeleton(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: List.generate(6, (_) => const Padding(padding: EdgeInsets.only(bottom: 10), child: Bone(h: 72, r: 10))),
          ),
        ),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(notificationsProvider)),
        data: (list) {
          if (list.isEmpty) return EmptyState(art: Art.noData(context), title: s.no_data);
          final now = DateTime.now();
          bool today(AppNotification n) {
            final d = n.at.toLocal();
            return d.year == now.year && d.month == now.month && d.day == now.day;
          }

          final groups = [(s.today, list.where(today).toList()), (s.earlier, list.where((n) => !today(n)).toList())];
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(notificationsProvider),
            child: ListView(padding: const EdgeInsets.fromLTRB(Gap.side, 4, Gap.side, 32), children: [
              for (final (title, items) in groups)
                if (items.isNotEmpty) ...[
                  SectionHeader(title: title, padding: const EdgeInsets.only(top: 14, bottom: 8)),
                  for (final n in items)
                    KCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      onTap: () async {
                        if (!n.isRead) {
                          await ref.read(apiProvider).markRead([n.id]);
                          ref.read(unreadProvider.notifier).set((ref.read(unreadProvider) - 1).clamp(0, 9999));
                          ref.invalidate(notificationsProvider);
                        }
                        if (context.mounted) await openLink(context, n.linkType, n.linkValue, (p) => context.push(p));
                      },
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: n.isRead ? c.surface2 : c.primary, borderRadius: BorderRadius.circular(Radii.iconBtn)),
                          child: Icon(_icon(n.type), size: 20, color: n.isRead ? c.text2 : c.onPrimary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                child: Text(n.title, style: context.t.body(weight: n.isRead ? FontWeight.w600 : FontWeight.w800)),
                              ),
                              if (!n.isRead) Container(width: 8, height: 8, decoration: BoxDecoration(color: c.accentStrong, shape: BoxShape.circle)),
                            ]),
                            const SizedBox(height: 3),
                            Text(n.body, style: context.t.body(size: 13, color: c.text2)),
                            if (n.imageUrl != null) ...[
                              const SizedBox(height: 8),
                              AspectRatio(aspectRatio: 16 / 7, child: TileImage(n.imageUrl, padding: 0, fit: BoxFit.cover, memWidth: 900)),
                            ],
                            const SizedBox(height: 4),
                            Text(dateTime(n.at, lang), style: context.t.label),
                          ]),
                        ),
                      ]),
                    ),
                ],
            ]),
          );
        },
      ),
    );
  }
}

/// Bell icon used on inner screens.
class BellButton extends ConsumerWidget {
  const BellButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      BarIcon(icon: LucideIcons.bell, label: context.s.notifications, dot: ref.watch(unreadProvider) > 0, onTap: () => context.push('/notifications'));
}
