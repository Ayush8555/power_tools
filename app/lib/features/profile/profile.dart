import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/models.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/shell.dart';
import '../auth/auth_screens.dart';

final _versionProvider = FutureProvider<String>((ref) async => (await PackageInfo.fromPlatform()).version);

/// Profile (PRD 6.18).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.c;
    final p = ref.watch(profileProvider).value;
    final mode = ref.watch(themeModeProvider);
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    Widget tile(IconData i, String label, VoidCallback onTap, {String? sub, Color? color}) => ListTile(
          leading: Icon(i, size: 21, color: color ?? c.text),
          title: Text(label, style: context.t.body(size: 15, weight: FontWeight.w600, color: color)),
          subtitle: sub == null ? null : Text(sub, style: context.t.label),
          trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
          onTap: onTap,
        );
    Widget group(List<Widget> children) => KCard(padding: EdgeInsets.zero, margin: const EdgeInsets.only(bottom: 12), child: Column(children: children));

    return Scaffold(
      backgroundColor: c.bg,
      appBar: KAppBar(title: s.profile),
      body: RefreshIndicator(
        onRefresh: () => ref.read(profileProvider.notifier).refresh(),
        child: ListView(padding: const EdgeInsets.fromLTRB(Gap.side, 14, Gap.side, 40), children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: AppColors.splashBg, borderRadius: BorderRadius.circular(Radii.card + 4)),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              const ToolPattern(color: AppColors.splashCream, opacity: .05),
              Positioned(
                left: -60,
                top: -70,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x55C2410C), Color(0x00C2410C)])),
                ),
              ),
              Positioned(right: -14, bottom: -18, child: Icon(p.isWholesale ? LucideIcons.store : LucideIcons.hardHat, size: 96, color: AppColors.splashCream.withValues(alpha: .07))),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  GestureDetector(onTap: () => _photo(context, ref), child: SpinRing(size: 64, child: _Photo(p))),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.displayName, style: context.t.body(size: 17, weight: FontWeight.w700, color: AppColors.splashCream)),
                      if (p.firmName != null) Text(p.ownerName, style: context.t.body(color: AppColors.splashCream.withValues(alpha: .75))),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        _Tag(p.isWholesale ? s.wholesale : s.retail, icon: p.isWholesale ? LucideIcons.crown : LucideIcons.user, gold: p.isWholesale),
                        _Tag(p.isOwner ? s.owner_role : s.staff_role),
                        if (p.customerCode != null) _Tag('${s.customer_code} ${p.customerCode}'),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          if (p.pendingChange) _Notice(s.change_pending(shopName(ref)), c.info),
          if (p.appliedWholesale) _Notice(s.applied_wholesale(shopName(ref)), c.info),
          group([
            tile(LucideIcons.userPen, s.edit_profile, () => context.push('/profile/edit')),
            tile(LucideIcons.keyRound, s.change_password, () => context.push('/profile/password')),
            tile(LucideIcons.bellRing, s.notification_settings, () => context.push('/profile/notifications')),
            if (p.isWholesale && p.isOwner) tile(LucideIcons.users, s.my_user_list, () => context.push('/profile/users')),
            if (!p.isWholesale && !p.appliedWholesale && p.isOwner) tile(LucideIcons.store, s.apply_wholesale, () => context.push('/profile/wholesale')),
          ]),
          KCard(
            margin: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Icon(LucideIcons.languages, size: 21, color: c.text), const SizedBox(width: 16), Text(s.language, style: context.t.body(size: 15, weight: FontWeight.w600))]),
              const SizedBox(height: 10),
              const LangChips(),
              const SizedBox(height: 16),
              Row(children: [Icon(LucideIcons.sunMoon, size: 21, color: c.text), const SizedBox(width: 16), Text(s.theme, style: context.t.body(size: 15, weight: FontWeight.w600))]),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: ThemeMode.system, label: _segLabel(s.theme_system), icon: const Icon(LucideIcons.smartphone, size: 16)),
                  ButtonSegment(value: ThemeMode.light, label: _segLabel(s.theme_light), icon: const Icon(LucideIcons.sun, size: 16)),
                  ButtonSegment(value: ThemeMode.dark, label: _segLabel(s.theme_dark), icon: const Icon(LucideIcons.moon, size: 16)),
                ],
                selected: {mode},
                onSelectionChanged: (v) => ref.read(themeModeProvider.notifier).set(v.first),
              )),
            ]),
          ),
          group([
            tile(LucideIcons.headset, s.support, () => context.push('/support')),
            tile(LucideIcons.shieldCheck, s.privacy_policy, () => context.push('/page/privacy_policy')),
            tile(LucideIcons.fileText, s.terms, () => context.push('/page/terms')),
            tile(LucideIcons.info, s.about_us, () => context.push('/page/about_us')),
          ]),
          group([
            tile(LucideIcons.logOut, s.logout, () async {
              if (await confirm(context, '${s.logout}?')) await signOut(ref);
            }),
            // Every login can ask for deletion (Play policy). For staff the database removes only that staff login (0018).
            tile(LucideIcons.userX, s.delete_acc, () => context.push('/profile/delete'), color: c.danger),
          ]),
          Center(child: Text(s.app_version(ref.watch(_versionProvider).value ?? ''), style: context.t.label)),
        ]),
      ),
    );
  }

  Future<void> _photo(BuildContext context, WidgetRef ref) async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 80);
    if (f == null) return;
    try {
      final api = ref.read(apiProvider);
      final path = await api.uploadCustomerPhoto(await f.readAsBytes(), 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await api.updateSettings(photoUrl: path);
      await ref.read(profileProvider.notifier).refresh();
    } catch (_) {
      if (context.mounted) toast(context, context.s.error_generic, error: true);
    }
  }
}

/// The profile photo lives in the private "customer" bucket; it is shown through a signed link (1 hour).
class _Photo extends StatefulWidget {
  const _Photo(this.p);
  final Profile p;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  static final Map<String, (String, DateTime)> _signed = {};
  String? _url;
  String? _for;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _Photo old) {
    super.didUpdateWidget(old);
    if (old.p.photoUrl != widget.p.photoUrl) _load();
  }

  Future<void> _load() async {
    final path = widget.p.photoUrl;
    _for = path;
    if (path == null || path.contains('..') || path.contains(':')) {
      if (mounted) setState(() => _url = null);
      return;
    }
    final hit = _signed[path];
    if (hit != null && hit.$2.isAfter(DateTime.now())) {
      if (mounted) setState(() => _url = hit.$1);
      return;
    }
    try {
      final u = await Supabase.instance.client.storage.from('customer').createSignedUrl(path, 3600);
      _signed[path] = (u, DateTime.now().add(const Duration(minutes: 50)));
      if (mounted && _for == path) setState(() => _url = u);
    } catch (_) {
      if (mounted && _for == path) setState(() => _url = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = widget.p;
    return Stack(children: [
      if (p.photoUrl == null || _url == null)
        Avatar(initials: p.initials, size: 64)
      else
        ClipOval(child: TileImage(_url, size: 64, padding: 0, radius: 32, fit: BoxFit.cover)),
      Positioned(
        right: 0,
        bottom: 0,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: c.accentStrong, shape: BoxShape.circle, border: Border.all(color: AppColors.splashBg, width: 2)),
          child: const Icon(LucideIcons.camera, size: 12, color: Colors.white),
        ),
      ),
    ]);
  }
}

/// A small label on the dark profile card; the wholesale one is gold and shines.
class _Tag extends StatelessWidget {
  const _Tag(this.t, {this.icon, this.gold = false});
  final String t;
  final IconData? icon;
  final bool gold;
  @override
  Widget build(BuildContext context) {
    const cream = AppColors.splashCream;
    final fg = gold ? const Color(0xFF3A2A06) : cream;
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: gold ? const LinearGradient(colors: [Color(0xFFF5C542), Color(0xFFE8A93A)]) : null,
        color: gold ? null : cream.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(Radii.chip),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
        Text(t, style: context.t.body(size: 11.5, weight: FontWeight.w700, color: fg)),
      ]),
    );
    return gold ? Shine(radius: Radii.chip, strength: .6, child: tag) : tag;
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(Radii.card)),
        child: Row(children: [
          Icon(LucideIcons.clock, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.t.body(size: 13, weight: FontWeight.w600, color: color))),
        ]),
      );
}

/// Edit profile: changes go to the admin as a request (PRD 6.18), nothing changes until approved.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final form = GlobalKey<FormState>();
  late final Profile p = ref.read(profileProvider).value!;
  late final fields = <String, TextEditingController>{
    'owner_name': TextEditingController(text: p.ownerName),
    if (p.isWholesale) 'firm_name': TextEditingController(text: p.firmName ?? ''),
    'phone': TextEditingController(text: p.phone ?? ''),
    'alt_phone': TextEditingController(text: p.altPhone ?? ''),
    'email': TextEditingController(text: p.email ?? ''),
    if (p.isWholesale) 'gstin': TextEditingController(text: p.gstin ?? ''),
    'address': TextEditingController(text: p.address ?? ''),
    'city': TextEditingController(text: p.city ?? ''),
    'state': TextEditingController(text: p.state ?? ''),
    'pincode': TextEditingController(text: p.pincode ?? ''),
  };
  bool busy = false;

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    final changes = <String, dynamic>{};
    fields.forEach((k, ctl) {
      final v = ctl.text.trim();
      if (v != ((p.j[k] as String?) ?? '')) changes[k] = k == 'gstin' ? v.toUpperCase() : v;
    });
    if (changes.isEmpty) return context.pop();
    setState(() => busy = true);
    try {
      await ref.read(apiProvider).requestProfileChange(changes);
      await ref.read(profileProvider.notifier).refresh();
      if (!mounted) return;
      toast(context, context.s.change_request_sent(shopName(ref)));
      context.pop();
    } catch (_) {
      if (mounted) toast(context, context.s.error_generic, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final labels = {
      'owner_name': s.owner_name, 'firm_name': s.firm_name, 'phone': s.mobile, 'alt_phone': s.alt_phone, 'email': s.email,
      'gstin': s.gstin, 'address': s.address, 'city': s.city, 'state': s.state, 'pincode': s.pincode,
    };
    return Scaffold(
      appBar: KAppBar(title: s.edit_profile),
      body: Form(
        key: form,
        child: ListView(padding: const EdgeInsets.all(Gap.side), children: [
          if (p.pendingChange) _Notice(s.change_pending(shopName(ref)), context.c.info),
          for (final e in fields.entries) ...[
            TextFormField(
              controller: e.value,
              keyboardType: switch (e.key) {
                'phone' || 'alt_phone' => TextInputType.phone,
                'email' => TextInputType.emailAddress,
                'pincode' => TextInputType.number,
                _ => TextInputType.text,
              },
              textCapitalization: e.key == 'gstin' ? TextCapitalization.characters : TextCapitalization.words,
              minLines: e.key == 'address' ? 2 : 1,
              maxLines: e.key == 'address' ? 4 : 1,
              validator: (v) => switch (e.key) {
                'owner_name' || 'phone' => (v ?? '').trim().isEmpty ? s.required : null,
                'gstin' => gstinCheck(context, v),
                'pincode' => (v ?? '').isEmpty || RegExp(r'^[1-9]\d{5}$').hasMatch(v!.trim()) ? null : s.invalid_pincode,
                _ => null,
              },
              decoration: InputDecoration(labelText: labels[e.key]),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          BusyButton(label: s.send, busy: busy, onPressed: _save),
        ]),
      ),
    );
  }
}

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final form = GlobalKey<FormState>();
  final cur = TextEditingController(), pw = TextEditingController(), pw2 = TextEditingController();
  bool busy = false;

  Future<void> _go() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    final auth = Supabase.instance.client.auth;
    try {
      await auth.signInWithPassword(email: auth.currentUser!.email!, password: cur.text);
    } catch (_) {
      if (mounted) {
        toast(context, context.s.wrong_password, error: true);
        setState(() => busy = false);
      }
      return;
    }
    try {
      await auth.updateUser(UserAttributes(password: pw.text));
      try {
        await auth.signOut(scope: SignOutScope.others);   // other phones must sign in with the new password
      } catch (_) {}
      if (!mounted) return;
      toast(context, context.s.password_updated);
      context.pop();
    } catch (e) {
      if (mounted) toast(context, authError(context, e), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      appBar: KAppBar(title: s.change_password),
      body: Form(
        key: form,
        child: ListView(padding: const EdgeInsets.all(Gap.side), children: [
          PasswordField(controller: cur, label: s.current_password, validator: (v) => (v ?? '').isEmpty ? s.required : null),
          const SizedBox(height: 14),
          PasswordField(
              controller: pw,
              label: s.new_password,
              validator: (v) => (v ?? '').length >= 8 && RegExp(r'[A-Za-z]').hasMatch(v!) && RegExp(r'\d').hasMatch(v) ? null : s.pw_rule),
          Padding(padding: const EdgeInsets.only(top: 4, left: 4), child: Text(s.pw_rule, style: context.t.label)),
          const SizedBox(height: 14),
          PasswordField(controller: pw2, label: s.confirm_password, action: TextInputAction.done, validator: (v) => v != pw.text ? s.pw_mismatch : null),
          const SizedBox(height: 22),
          BusyButton(label: s.update_password, busy: busy, onPressed: _go),
        ]),
      ),
    );
  }
}

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  ConsumerState<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends ConsumerState<NotificationSettingsScreen> {
  late bool offers = ref.read(profileProvider).value?.offersPush ?? true;
  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      appBar: KAppBar(title: s.notification_settings),
      body: ListView(padding: const EdgeInsets.all(Gap.side), children: [
        KCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            SwitchListTile(value: true, onChanged: null, title: Text(s.order_updates_always), secondary: const Icon(LucideIcons.package)),
            SwitchListTile(
              value: offers,
              title: Text(s.offers_reminders),
              secondary: const Icon(LucideIcons.badgePercent),
              onChanged: (v) async {
                setState(() => offers = v);
                try {
                  await ref.read(apiProvider).updateSettings(offersPush: v);
                  await ref.read(profileProvider.notifier).refresh();
                } catch (_) {
                  if (context.mounted) {
                    setState(() => offers = !v);
                    toast(context, s.error_generic, error: true);
                  }
                }
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

/// My User List (PRD 6.17): owner of a wholesale account adds staff who share prices and cart rules.
class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});
  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

final _staffProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => ref.read(apiProvider).staff());

class _StaffScreenState extends ConsumerState<StaffScreen> {
  Future<void> _add() async {
    final s = context.s;
    final name = TextEditingController(), phone = TextEditingController(), email = TextEditingController();
    final key = GlobalKey<FormState>();
    var busy = false;
    String? err;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(d).bottom),
          child: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.add_user, style: d.t.section),
              const SizedBox(height: 12),
              TextFormField(controller: name, decoration: InputDecoration(labelText: s.staff_name), validator: (v) => (v ?? '').trim().isEmpty ? s.required : null),
              const SizedBox(height: 10),
              TextFormField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: s.mobile)),
              const SizedBox(height: 10),
              TextFormField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: s.email),
                  validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : s.invalid_email),
              const SizedBox(height: 16),
              if (err != null)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(err!, style: d.t.body(color: d.c.danger))),
              BusyButton(
                label: s.send,
                busy: busy,
                onPressed: () async {
                  if (!key.currentState!.validate()) return;
                  set(() {
                    busy = true;
                    err = null;
                  });
                  try {
                    await ref.read(apiProvider).inviteStaff(name.text.trim(), phone.text.trim(), email.text.trim());
                    if (d.mounted) Navigator.pop(d);
                    if (mounted) toast(context, s.invite_sent(email.text.trim()));
                    ref.invalidate(_staffProvider);
                  } catch (e) {
                    // shown in the sheet: a snackbar would sit under it
                    set(() {
                      busy = false;
                      err = e.toString().contains('email_in_use') ? s.email_in_use : e.toString().contains('invite_failed') ? s.invite_failed : s.error_generic;
                    });
                  }
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final async = ref.watch(_staffProvider);
    return Scaffold(
      appBar: KAppBar(title: s.my_user_list),
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(LucideIcons.userPlus), label: Text(s.add_user)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(_staffProvider)),
        data: (list) => ListView(padding: const EdgeInsets.fromLTRB(Gap.side, 12, Gap.side, 100), children: [
          for (final u in list)
            KCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Avatar(initials: '${u['name'] ?? '?'}'.trim().isEmpty ? '?' : '${u['name']}'.trim()[0].toUpperCase(), size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${u['name'] ?? ''}', style: context.t.body(weight: FontWeight.w700)),
                    Text([u['phone'], u['email']].whereType<String>().join(' · '), style: context.t.label),
                    Text(u['role'] == 'owner' ? s.owner_role : u['role'] == 'invited' ? s.invite_pending : s.staff_role,
                        style: context.t.body(size: 12, color: c.accent, weight: FontWeight.w600)),
                  ]),
                ),
                if (u['role'] == 'staff')
                  Switch(
                    value: u['is_active'] == true,
                    onChanged: (v) async {
                      await ref.read(apiProvider).setStaffActive(u['id'] as String, v);
                      ref.invalidate(_staffProvider);
                    },
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// A retail customer applies to become a wholesaler. Stays retail until the admin approves.
class ApplyWholesaleScreen extends ConsumerStatefulWidget {
  const ApplyWholesaleScreen({super.key});
  @override
  ConsumerState<ApplyWholesaleScreen> createState() => _ApplyWholesaleScreenState();
}

class _ApplyWholesaleScreenState extends ConsumerState<ApplyWholesaleScreen> {
  final form = GlobalKey<FormState>();
  final firm = TextEditingController(), gstin = TextEditingController();
  late final address = TextEditingController(text: ref.read(profileProvider).value?.address ?? '');
  List<int>? photo;
  bool busy = false;

  Future<void> _go() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final api = ref.read(apiProvider);
      String? path;
      if (photo != null) path = await api.uploadCustomerPhoto(photo!, 'shop.jpg');
      await api.applyWholesale(firm.text.trim(), gstin.text.trim(), address.text.trim(), path);
      await ref.read(profileProvider.notifier).refresh();
      if (!mounted) return;
      celebrate(context, big: false);
      toast(context, context.s.applied_wholesale(shopName(ref)));
      context.pop();
    } catch (_) {
      if (mounted) toast(context, context.s.error_generic, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    return Scaffold(
      appBar: KAppBar(title: s.apply_wholesale),
      body: Form(
        key: form,
        child: ListView(padding: const EdgeInsets.all(Gap.side), children: [
          Text(s.wholesale_sub, style: context.t.body(color: c.text2)),
          const SizedBox(height: 16),
          TextFormField(controller: firm, decoration: InputDecoration(labelText: s.firm_name), validator: (v) => (v ?? '').trim().isEmpty ? s.required : null),
          const SizedBox(height: 12),
          TextFormField(
              controller: gstin,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [LengthLimitingTextInputFormatter(15)],
              decoration: InputDecoration(labelText: s.gstin_opt),
              validator: (v) => gstinCheck(context, v)),
          const SizedBox(height: 12),
          TextFormField(
              controller: address,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: s.shop_address),
              validator: (v) => (v ?? '').trim().isEmpty ? s.required : null),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
              if (f != null) {
                final b = await f.readAsBytes();
                setState(() => photo = b);
              }
            },
            icon: Icon(photo == null ? LucideIcons.imagePlus : LucideIcons.circleCheck, size: 18),
            label: Text(photo == null ? s.shop_photo_opt : s.change_photo),
          ),
          const SizedBox(height: 20),
          BusyButton(label: s.send, busy: busy, onPressed: _go),
        ]),
      ),
    );
  }
}

/// Delete my account (PRD 6.19 / Play policy): what goes, what stays, password confirm.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final pw = TextEditingController();
  bool busy = false;

  Future<void> _go() async {
    final s = context.s;
    if (pw.text.isEmpty) return toast(context, s.delete_confirm_pw, error: true);
    if (!await confirm(context, s.delete_acc, body: s.delete_when, danger: true, yes: s.delete_acc)) return;
    setState(() => busy = true);
    final auth = Supabase.instance.client.auth;
    try {
      await auth.signInWithPassword(email: auth.currentUser!.email!, password: pw.text);
    } catch (_) {
      if (mounted) {
        toast(context, s.wrong_password, error: true);
        setState(() => busy = false);
      }
      return;
    }
    try {
      await ref.read(apiProvider).requestDeletion();
      if (!mounted) return;
      await showDialog(context: context, builder: (d) => AlertDialog(content: Text(s.delete_done), actions: [FilledButton(onPressed: () => Navigator.pop(d), child: Text(s.done))]));
      await signOut(ref);
    } catch (_) {
      if (mounted) toast(context, s.error_generic, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    Widget block(IconData i, Color col, String title, String body) => KCard(
          margin: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, color: col, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: context.t.body(weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(body, style: context.t.body(color: c.text2)),
              ]),
            ),
          ]),
        );
    return Scaffold(
      appBar: KAppBar(title: s.delete_acc),
      body: ListView(padding: const EdgeInsets.all(Gap.side), children: [
        block(LucideIcons.trash2, c.danger, s.delete_what_deleted, s.delete_deleted_list),
        block(LucideIcons.archive, c.info, s.delete_what_kept, s.delete_kept_list),
        block(LucideIcons.calendarClock, c.warning, s.delete_when_title, s.delete_when),
        const SizedBox(height: 8),
        PasswordField(controller: pw, label: s.delete_confirm_pw, action: TextInputAction.done),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
            onPressed: busy ? null : _go,
            child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(s.delete_acc),
          ),
        ),
      ]),
    );
  }
}

/// Help & Support: call, WhatsApp, write to us, past requests with replies.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});
  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

final _ticketsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => ref.read(apiProvider).myTickets());

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final subject = TextEditingController(), message = TextEditingController();
  bool busy = false;

  Future<void> _send() async {
    final s = context.s;
    if (subject.text.trim().isEmpty || message.text.trim().isEmpty) return toast(context, s.required, error: true);
    setState(() => busy = true);
    try {
      await ref.read(apiProvider).createTicket(subject.text.trim(), message.text.trim());
      subject.clear();
      message.clear();
      ref.invalidate(_ticketsProvider);
      if (mounted) {
        celebrate(context, big: false);
        toast(context, s.ticket_sent);
      }
    } catch (_) {
      if (mounted) toast(context, s.error_generic, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    final st = ref.watch(publicSettingsProvider).value ?? const {};
    final phone = st['support_phone'] as String?;
    final wa = st['support_whatsapp'] as String?;
    final tickets = ref.watch(_ticketsProvider).value ?? const [];
    return Scaffold(
      appBar: KAppBar(title: s.support),
      body: ListView(padding: const EdgeInsets.all(Gap.side), children: [
        Row(children: [
          if (phone?.isNotEmpty ?? false)
            Expanded(
              child: FilledButton.icon(
                  onPressed: () => launchUrl(Uri.parse('tel:$phone')), icon: const Icon(LucideIcons.phone, size: 18), label: Text(s.call)),
            ),
          const SizedBox(width: 10),
          if (wa?.isNotEmpty ?? false)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://wa.me/${wa!.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication),
                icon: const Icon(LucideIcons.messageCircle, size: 18),
                label: Text(s.whatsapp),
              ),
            ),
        ]),
        if ((st['support_email'] as String?)?.isNotEmpty ?? false) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse('mailto:${st['support_email']}')),
            icon: const Icon(LucideIcons.mail, size: 18),
            label: Text(st['support_email'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
        SectionHeader(title: s.write_to_us, padding: const EdgeInsets.only(top: 20, bottom: 10)),
        TextField(controller: subject, maxLength: 120, decoration: InputDecoration(labelText: s.subject)),
        const SizedBox(height: 4),
        TextField(controller: message, minLines: 3, maxLines: 6, maxLength: 2000, decoration: InputDecoration(labelText: s.message, alignLabelWithHint: true)),
        const SizedBox(height: 8),
        BusyButton(label: s.send, busy: busy, onPressed: _send),
        if (tickets.isNotEmpty) ...[
          SectionHeader(title: s.my_requests, padding: const EdgeInsets.only(top: 24, bottom: 10)),
          for (final t in tickets)
            KCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${t['subject']}', style: context.t.body(weight: FontWeight.w700))),
                  Text(switch (t['status']) { 'replied' => s.replied, 'closed' => s.closed, _ => s.open_status },
                      style: context.t.body(size: 12, weight: FontWeight.w700, color: t['status'] == 'replied' ? c.success : c.muted)),
                ]),
                const SizedBox(height: 4),
                Text('${t['message']}', style: context.t.body(color: c.text2)),
                for (final r in ((t['replies'] as List?) ?? const []).cast<Map>())
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.smallBtn)),
                    child: Text('${r['message'] ?? r['text'] ?? ''}', style: context.t.body(size: 13)),
                  ),
                const SizedBox(height: 4),
                Text(dateTime(parseDate(t['created_at']) ?? DateTime.now(), lang), style: context.t.label),
              ]),
            ),
        ],
      ]),
    );
  }
}

/// One-line segment label that shrinks instead of breaking a word on narrow (360dp) phones and long Telugu text.
Widget _segLabel(String text) => FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));
