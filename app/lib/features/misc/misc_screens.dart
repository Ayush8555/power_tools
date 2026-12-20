import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
import '../../core/router.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/basics.dart';
import '../auth/auth_screens.dart';

/// Privacy Policy, Terms, About Us: text kept in settings in 4 languages, readable before sign-in.
class PolicyPage extends ConsumerWidget {
  const PolicyPage({super.key, required this.keyName});
  final String keyName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final lang = ref.watch(langProvider);
    final title = switch (keyName) { 'privacy_policy' => s.privacy_policy, 'terms' => s.terms, _ => s.about_us };
    final async = ref.watch(publicSettingsProvider);
    return Scaffold(
      appBar: KAppBar(title: title),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(publicSettingsProvider)),
        data: (st) {
          final m = st[keyName];
          final k = lang == 'hi_Latn' ? 'hil' : lang;
          String text = '';
          if (m is Map) text = ((m[k] as String?)?.trim().isNotEmpty ?? false) ? m[k] as String : (m['en'] as String? ?? '');
          if (m is String) text = m;
          if (text.trim().isEmpty) return EmptyState(art: Art.noData(context), title: s.no_data);
          return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 40), children: [
            for (final para in text.split(RegExp(r'\n\s*\n')))
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: para.trim().startsWith('#')
                    ? Text(headingCase(context, para.trim().replaceFirst(RegExp(r'^#+\s*'), '')), style: context.t.section.copyWith(fontSize: 18))
                    : SelectableText(para.trim(), style: context.t.body(size: 15).copyWith(height: 1.55)),
              ),
          ]);
        },
      ),
    );
  }
}

class _Blocker extends StatelessWidget {
  const _Blocker({required this.icon, required this.title, required this.body, this.action, this.onAction});
  final IconData icon;
  final String title, body;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            const Spacer(),
            Text(Env.brand.toUpperCase(), style: context.t.section.copyWith(color: c.accent, fontSize: 16)),
            const SizedBox(height: 28),
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle),
              child: Icon(icon, size: 48, color: c.primary),
            ),
            const SizedBox(height: 24),
            Text(title, textAlign: TextAlign.center, style: context.t.screenHeading),
            const SizedBox(height: 10),
            Text(body, textAlign: TextAlign.center, style: context.t.body(size: 15, color: c.text2)),
            const Spacer(),
            if (action != null) SizedBox(width: double.infinity, height: 52, child: FilledButton(onPressed: onAction, child: Text(action!))),
          ]),
        ),
      ),
    );
  }
}

class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return _Blocker(
      icon: LucideIcons.download,
      title: s.force_update_title,
      body: s.force_update_body,
      action: s.update_now,
      onAction: () => launchUrl(Uri.parse(Env.storeUrl), mode: LaunchMode.externalApplication),
    );
  }
}

class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final msg = ref.watch(publicSettingsProvider).value?['maintenance_message'] as String? ?? '';
    return _Blocker(
      icon: LucideIcons.wrench,
      title: Env.brand,
      body: msg,
      action: s.retry,
      onAction: () {
        ref.invalidate(publicSettingsProvider);
        ref.invalidate(gateProvider);
      },
    );
  }
}
