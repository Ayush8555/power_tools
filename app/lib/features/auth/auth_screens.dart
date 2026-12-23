import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/api.dart';
import '../../core/env.dart';
import '../../core/services/push.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/shell.dart';

SupabaseClient get _sb => Supabase.instance.client;

/// EN · हिं · తె · HING — switches the whole app at once.
class LangChips extends ConsumerWidget {
  const LangChips({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final cur = ref.watch(langProvider);
    const opts = [('en', 'EN'), ('hi', 'हिं'), ('te', 'తె'), ('hi_Latn', 'HING')];
    return Wrap(spacing: 6, children: [
      for (final (tag, label) in opts)
        ChoiceChip(
          label: Text(label),
          selected: cur == tag,
          showCheckmark: false,
          labelStyle: TextStyle(
            fontFamily: tag == 'hi' ? 'Mukta' : (tag == 'te' ? 'HindGuntur' : 'Plex'),
            fontWeight: FontWeight.w700,
            color: cur == tag ? c.onPrimary : c.text,
          ),
          selectedColor: c.primary,
          backgroundColor: c.surface,
          side: BorderSide(color: cur == tag ? c.primary : c.line),
          onSelected: (_) => ref.read(localeProvider.notifier).set(localeFromTag(tag)),
        ),
    ]);
  }
}

class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.title, this.subtitle, required this.children, this.back = false});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool back;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const cream = AppColors.splashCream;
    return Scaffold(
      backgroundColor: c.bg,
      body: ListView(padding: EdgeInsets.zero, children: [
        // the workshop band: tool pattern, turning gear, drill and sparks behind the page name
        WorkshopHero(
          height: back ? 196 : 236,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (back)
                  IconButton(
                      color: cream,
                      onPressed: () => context.canPop() ? context.pop() : context.go('/signin'),
                      icon: const Icon(LucideIcons.arrowLeft)),
                const Spacer(),
                const LangChips(),
              ]),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 110),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Env.brand.toUpperCase(), style: context.t.section.copyWith(color: const Color(0xFFE8773F), fontSize: 15, letterSpacing: 1.2)),
                  const SizedBox(height: 4),
                  Text(headingCase(context, title), style: context.t.display.copyWith(color: cream)),
                  if (subtitle != null && subtitle!.length > 30) ...[
                    const SizedBox(height: 6),
                    Text(subtitle!, style: context.t.body(size: 14, color: cream.withValues(alpha: .8))),
                  ] else if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    HandWrite(subtitle!,
                        id: 'auth-$title',
                        delay: const Duration(milliseconds: 250),
                        duration: const Duration(milliseconds: 900),
                        style: HandWrite.hand(const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFFF5C27A)))),
                  ],
                ]),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ]),
    );
  }
}

String? _req(BuildContext c, String? v) => (v == null || v.trim().isEmpty) ? c.s.required : null;
String? _email(BuildContext c, String? v) =>
    _req(c, v) ?? (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim()) ? null : c.s.invalid_email);
/// A real Indian mobile: 10 digits starting 6-9 (an optional +91/91/0 in front is dropped),
/// and not an obvious dummy such as 9999999999, 9876543210 or 6789012345.
String? indianMobile(String? v) {
  var d = (v ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  if (!RegExp(r'^[6-9]\d{9}$').hasMatch(d)) return null;
  if (RegExp(r'^(\d)\1{9}$').hasMatch(d)) return null;
  if ('01234567890123456789'.contains(d) || '98765432109876543210'.contains(d)) return null;
  if (RegExp(r'^(\d)\1{6}').hasMatch(d.substring(1)) || RegExp(r'^(\d\d)\1{4}$').hasMatch(d)) return null;
  return d;
}

String? _mobile(BuildContext c, String? v) => _req(c, v) ?? (indianMobile(v) != null ? null : c.s.invalid_mobile);
String? _pin(BuildContext c, String? v) => _req(c, v) ?? (RegExp(r'^[1-9]\d{5}$').hasMatch(v!.trim()) ? null : c.s.invalid_pincode);
String? _pw(BuildContext c, String? v) =>
    _req(c, v) ?? (v!.length >= 8 && RegExp(r'[A-Za-z]').hasMatch(v) && RegExp(r'\d').hasMatch(v) ? null : c.s.pw_rule);
String? gstinCheck(BuildContext c, String? v, {bool optional = true}) {
  final t = (v ?? '').trim().toUpperCase();
  if (t.isEmpty) return optional ? null : c.s.required;
  return RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$').hasMatch(t) ? null : c.s.invalid_gstin;
}

String authError(BuildContext context, Object e) {
  final s = context.s;
  final m = e is AuthException ? e.message.toLowerCase() : e.toString().toLowerCase();
  if (m.contains('reset_password_needed')) return s.reset_password_needed;
  if (m.contains('invalid login')) return s.sign_in_error;
  if (m.contains('not confirmed')) return s.email_not_confirmed;
  // The server refuses a sign-up whose mobile is invalid or already belongs to another account
  // (the check runs in the database, which GoTrue reports as "Database error saving new user").
  if (m.contains('database error saving new user') || m.contains('mobile')) return s.mobile_in_use;
  if (m.contains('already registered') || m.contains('already been registered') || m.contains('exists')) return s.email_in_use;
  if (m.contains('expired') || m.contains('invalid') && m.contains('otp') || m.contains('token')) return s.wrong_otp;
  if (m.contains('rate') || m.contains('too many') || m.contains('seconds')) return s.too_many_tries;
  if (m.contains('timeoutexception')) return s.slow_net;
  if (m.contains('socket') || m.contains('network') || m.contains('host lookup')) return s.offline;
  return s.error_generic;
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.validator, this.action = TextInputAction.next, this.onSubmit});
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final TextInputAction action;
  final VoidCallback? onSubmit;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool hide = true;
  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: hide,
        textInputAction: widget.action,
        autofillHints: const [AutofillHints.password],
        validator: widget.validator,
        onFieldSubmitted: (_) => widget.onSubmit?.call(),
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: const Icon(LucideIcons.lockKeyhole, size: 20),
          suffixIcon: IconButton(
            icon: Icon(hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 20),
            onPressed: () => setState(() => hide = !hide),
          ),
        ),
      );
}

class BusyButton extends StatelessWidget {
  const BusyButton({super.key, required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: context.c.onPrimary))
              : Text(label),
        ),
      );
}

// ================================================================ sign in
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(text: prefs.get('last_email') as String? ?? '');
  final pw = TextEditingController();
  bool busy = false;
  String? error;

  Future<void> _go() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final e = email.text.trim().toLowerCase();
    try {
      await _sb.auth.signInWithPassword(email: e, password: pw.text);
      await prefs.put('last_email', e);
      TextInput.finishAutofillContext();
      ref.invalidate(profileProvider);
    } on AuthException catch (x) {
      if (!mounted) return;
      if (x.message.toLowerCase().contains('not confirmed')) {
        pendingLoginPassword = (email: e, password: pw.text);
        try {
          await _sb.auth.resend(type: OtpType.signup, email: e);
        } catch (_) {}
        if (mounted) context.push('/otp?email=${Uri.encodeComponent(e)}');
      }
      setState(() => error = authError(context, x));
    } catch (x) {
      if (mounted) setState(() => error = authError(context, x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    return _AuthFrame(
      title: s.welcome_back,
      subtitle: s.sign_in,
      children: [
        Form(
          key: form,
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (v) => _email(context, v),
                decoration: InputDecoration(labelText: s.email, prefixIcon: const Icon(LucideIcons.mail, size: 20)),
              ),
              const SizedBox(height: 14),
              PasswordField(controller: pw, label: s.password, validator: (v) => _req(context, v), action: TextInputAction.done, onSubmit: _go),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => context.push('/forgot'), child: Text(s.forgot_pw)),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(error!, style: context.t.body(color: c.danger, weight: FontWeight.w600)),
                ),
              BusyButton(label: s.sign_in, busy: busy, onPressed: _go),
              const SizedBox(height: 22),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(s.new_here, style: context.t.body(color: c.text2)),
                TextButton(onPressed: () => context.push('/signup'), child: Text(s.create_acc)),
              ]),
              const SizedBox(height: 18),
              Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
                TextButton(onPressed: () => context.push('/page/privacy_policy'), child: Text(s.privacy_policy, style: context.t.label)),
                TextButton(onPressed: () => context.push('/page/terms'), child: Text(s.terms, style: context.t.label)),
              ]),
            ]),
          ),
        ),
      ],
    );
  }
}

// ================================================================ sign up
/// Photo chosen on the wholesale form waits here until the email is verified.
List<int>? pendingShopPhoto;

/// What the person typed on the sign-up form, kept in memory until the email code is entered (C1):
/// an earlier, unconfirmed sign-up for the same email (by someone else) keeps its own password and data in
/// GoTrue, so after the code the app sets the typed password again and rebuilds the fresh account from this.
({String email, String password, Map<String, dynamic> data})? pendingSignup;

/// Password typed on the sign-in screen for an account whose email was not confirmed yet (used after the code).
({String email, String password})? pendingLoginPassword;

/// After a signup / recovery code: the typed password becomes the only one and every other session is signed out.
/// Confirming an email makes the old password unusable (0022, D1), so this step must succeed. If it does not,
/// the app signs out here as well and asks the person to set a password with "Forgot password".
Future<void> securePassword(String password) async {
  try {
    await _sb.auth.updateUser(UserAttributes(password: password));
    await _sb.auth.signOut(scope: SignOutScope.others);
  } catch (_) {
    try {
      await _sb.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    throw const AuthException('reset_password_needed');
  }
}

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});
  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final form = GlobalKey<FormState>();
  String kind = 'retail';
  final name = TextEditingController(), mobile = TextEditingController(), email = TextEditingController();
  final pw = TextEditingController(), pw2 = TextEditingController(), city = TextEditingController(), pin = TextEditingController();
  final firm = TextEditingController(), gstin = TextEditingController(), address = TextEditingController();
  List<int>? photo;
  bool agree = false, busy = false;
  String? error;

  Future<void> _go() async {
    final s = context.s;
    setState(() => error = null);
    if (!form.currentState!.validate()) return;
    if (!agree) return setState(() => error = s.must_agree);
    setState(() => busy = true);
    final e = email.text.trim().toLowerCase();
    try {
      final phone = indianMobile(mobile.text)!;
      // an old sign-up for this email whose code expired long ago no longer blocks it (C1)
      try {
        await _sb.rpc('release_stale_signup', params: {'p_email': e});
      } catch (_) {}
      final data = <String, dynamic>{
        'kind': kind,
        'owner_name': name.text.trim(),
        'phone': phone,
        'city': city.text.trim(),
        'pincode': pin.text.trim(),
        'language': Api.serverLang(ref.read(langProvider)),
        if (kind == 'wholesale') ...{
          'firm_name': firm.text.trim(),
          'gstin': gstin.text.trim().toUpperCase(),
          'address': address.text.trim(),
        },
      };
      await _sb.auth.signUp(email: e, password: pw.text, data: data);
      pendingSignup = (email: e, password: pw.text, data: data);
      pendingShopPhoto = kind == 'wholesale' ? photo : null;
      await prefs.put('last_email', e);
      if (mounted) context.push('/otp?email=${Uri.encodeComponent(e)}');
    } catch (x) {
      if (mounted) setState(() => error = authError(context, x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
    if (f == null) return;
    final b = await f.readAsBytes();
    setState(() => photo = b);
  }

  Widget _kindCard(String k, IconData icon, String title, String sub) {
    final c = context.c;
    final on = kind == k;
    return Expanded(
      child: Material(
        color: on ? c.primary : c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card), side: BorderSide(color: on ? c.primary : c.line, width: 1.4)),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: () => setState(() => kind = k),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, color: on ? c.onPrimary : c.accent, size: 24),
                const Spacer(),
                Icon(on ? LucideIcons.circleCheck : LucideIcons.circle, size: 20, color: on ? c.onPrimary : c.muted),
              ]),
              const SizedBox(height: 12),
              Text(title, style: context.t.body(size: 15, weight: FontWeight.w700, color: on ? c.onPrimary : c.text)),
              const SizedBox(height: 2),
              Text(sub, style: context.t.body(size: 12.5, color: on ? c.onPrimary.withValues(alpha: .8) : c.text2)),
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
    const gap = SizedBox(height: 14);
    return _AuthFrame(
      title: s.create_acc,
      back: true,
      children: [
        Text(s.i_am_a, style: context.t.label),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _kindCard('retail', LucideIcons.user, s.retail_title, s.retail_sub),
            const SizedBox(width: 10),
            _kindCard('wholesale', LucideIcons.store, s.wholesale_title, s.wholesale_sub),
          ]),
        ),
        if (kind == 'wholesale')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.info, size: 16, color: c.info),
              const SizedBox(width: 6),
              Expanded(child: Text(s.wait_approval, style: context.t.body(size: 12.5, color: c.text2))),
            ]),
          ),
        const SizedBox(height: 20),
        Form(
          key: form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s.your_details, style: context.t.section.copyWith(fontSize: 17)),
            const SizedBox(height: 10),
            TextFormField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: (v) => _req(context, v),
                decoration: InputDecoration(labelText: s.owner_name)),
            gap,
            TextFormField(
                controller: mobile,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(14)],
                validator: (v) => _mobile(context, v),
                decoration: InputDecoration(labelText: '${s.mobile} *', prefixText: '+91 ')),
            gap,
            TextFormField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: (v) => _email(context, v),
                decoration: InputDecoration(labelText: s.email)),
            gap,
            PasswordField(controller: pw, label: s.password, validator: (v) => _pw(context, v)),
            Padding(padding: const EdgeInsets.only(top: 4, left: 4), child: Text(s.pw_rule, style: context.t.label)),
            gap,
            PasswordField(
                controller: pw2, label: s.confirm_password, validator: (v) => v != pw.text ? s.pw_mismatch : null),
            gap,
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: TextFormField(
                      controller: city,
                      textCapitalization: TextCapitalization.words,
                      validator: (v) => _req(context, v),
                      decoration: InputDecoration(labelText: s.city))),
              const SizedBox(width: 10),
              Expanded(
                  child: TextFormField(
                      controller: pin,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      validator: (v) => _pin(context, v),
                      decoration: InputDecoration(labelText: s.pincode))),
            ]),
            if (kind == 'wholesale') ...[
              gap,
              TextFormField(
                  controller: firm,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => _req(context, v),
                  decoration: InputDecoration(labelText: s.firm_name)),
              gap,
              TextFormField(
                  controller: gstin,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [LengthLimitingTextInputFormatter(15)],
                  validator: (v) => gstinCheck(context, v),
                  decoration: InputDecoration(labelText: s.gstin_opt)),
              gap,
              TextFormField(
                  controller: address,
                  minLines: 2,
                  maxLines: 4,
                  validator: (v) => _req(context, v),
                  decoration: InputDecoration(labelText: s.shop_address, alignLabelWithHint: true)),
              gap,
              Text(s.shop_photo_opt, style: context.t.label),
              const SizedBox(height: 6),
              Row(children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.card)),
                  clipBehavior: Clip.antiAlias,
                  child: photo == null
                      ? Icon(LucideIcons.store, color: c.muted)
                      : Image.memory(Uint8ListX.from(photo!), fit: BoxFit.cover),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(LucideIcons.imagePlus, size: 18),
                    label: Text(photo == null ? s.add_photo : s.change_photo)),
              ]),
            ],
            const SizedBox(height: 16),
            InkWell(
              onTap: () => setState(() => agree = !agree),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Checkbox(value: agree, onChanged: (v) => setState(() => agree = v ?? false)),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(children: [
                      Text(s.agree_terms, style: context.t.body(color: c.text2)),
                      TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 28)),
                          onPressed: () => context.push('/page/terms'),
                          child: Text(s.terms)),
                      const Text('  '),
                      TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 28)),
                          onPressed: () => context.push('/page/privacy_policy'),
                          child: Text(s.privacy_policy)),
                    ]),
                  ),
                ),
              ]),
            ),
            if (error != null)
              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(error!, style: context.t.body(color: c.danger, weight: FontWeight.w600))),
            const SizedBox(height: 8),
            BusyButton(label: s.send_otp, busy: busy, onPressed: _go),
          ]),
        ),
      ],
    );
  }
}

abstract final class Uint8ListX {
  static Uint8List from(List<int> b) => b is Uint8List ? b : Uint8List.fromList(b);
}

// ================================================================ OTP
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.email});
  final String email;
  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final code = TextEditingController();
  int wait = 30;
  Timer? t;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    wait = 30;
    t?.cancel();
    t = Timer.periodic(const Duration(seconds: 1), (x) {
      if (!mounted) return x.cancel();
      setState(() => wait--);
      if (wait <= 0) x.cancel();
    });
  }

  @override
  void dispose() {
    t?.cancel();
    code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (code.text.length != 6) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await _sb.auth.verifyOTP(type: OtpType.signup, email: widget.email, token: code.text);
      final p = pendingSignup;
      final lp = pendingLoginPassword;
      if (p != null && p.email == widget.email) {
        await securePassword(p.password);
        pendingSignup = null;
        final r = await _sb.rpc('refresh_my_signup', params: {'p_data': p.data});
        if (r is Map && r['error'] != null) throw AuthException(r['error'].toString());
      } else if (lp != null && lp.email == widget.email) {
        await securePassword(lp.password);
        pendingLoginPassword = null;
      } else {
        // the typed password is not known here (app restarted): sign out and set one with "Forgot password"
        await _sb.auth.signOut(scope: SignOutScope.local);
        throw const AuthException('reset_password_needed');
      }
      final photo = pendingShopPhoto;
      if (photo != null) {
        try {
          final api = ref.read(apiProvider);
          await api.setShopPhoto(await api.uploadCustomerPhoto(photo, 'shop.jpg'));
        } catch (_) {/* photo can be added later from profile */}
        pendingShopPhoto = null;
      }
      ref.invalidate(profileProvider);
      if (mounted) {
        celebrate(context); // account made: a welcome party on the way in
        context.go('/splash');
      }
    } catch (x) {
      if (mounted) setState(() => error = authError(context, x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return _AuthFrame(
      title: s.enter_otp,
      back: true,
      children: [
        SentTo(email: widget.email),
        const SizedBox(height: 18),
        OtpBoxes(controller: code, onDone: _verify),
        if (error != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: context.t.body(color: context.c.danger, weight: FontWeight.w600))),
        const SizedBox(height: 20),
        BusyButton(label: s.verify, busy: busy, onPressed: _verify),
        const SizedBox(height: 12),
        Center(
          child: wait > 0
              ? Text(s.resend_in(wait), style: context.t.label)
              : TextButton(
                  onPressed: () async {
                    try {
                      await _sb.auth.resend(type: OtpType.signup, email: widget.email);
                      _tick();
                    } catch (x) {
                      if (context.mounted) setState(() => error = authError(context, x));
                    }
                  },
                  child: Text(s.resend)),
        ),
      ],
    );
  }
}

/// "We sent a 6-digit code to" and the whole email on its own line, across the full width.
class SentTo extends StatelessWidget {
  const SentTo({super.key, required this.email});
  final String email;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.input),
        border: Border.all(color: c.line),
      ),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.iconBtn)),
          child: Icon(LucideIcons.mailCheck, size: 20, color: c.accentStrong),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.s.otp_code_sent, style: context.t.body(size: 13, color: c.text2)),
            const SizedBox(height: 2),
            // one line, made smaller when it is long, so the address is never broken in the middle
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(email, maxLines: 1, style: context.t.body(size: 15, weight: FontWeight.w700)),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Six boxes over one hidden field: paste and SMS/email autofill both work. A tap anywhere on the boxes
/// brings the keyboard back, also after it was closed with the back key.
class OtpBoxes extends StatefulWidget {
  const OtpBoxes({super.key, required this.controller, required this.onDone});
  final TextEditingController controller;
  final VoidCallback onDone;
  @override
  State<OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<OtpBoxes> {
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(_redraw);
    // open the keyboard once the page has finished sliding in
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 250), _open));
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _open() {
    if (!mounted) return;
    if (focus.hasFocus) {
      // already focused but the keyboard was put away: ask Android to show it again
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      focus.requestFocus();
    }
  }

  @override
  void dispose() {
    focus.removeListener(_redraw);
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final v = widget.controller.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _open,
      child: Stack(children: [
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            // keep the real field visible to screen readers (Opacity 0 would hide it from them)
            alwaysIncludeSemantics: true,
            child: TextField(
              controller: widget.controller,
              focusNode: focus,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              showCursor: false,
              enableInteractiveSelection: false,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              onTap: _open,
              onChanged: (t) {
                setState(() {});
                if (t.length == 6) widget.onDone();
              },
            ),
          ),
        ),
        IgnorePointer(
          child: ExcludeSemantics(
            child: Row(
              children: List.generate(6, (i) {
                final active = focus.hasFocus && (i == v.length || (v.length == 6 && i == 5));
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 5, right: i == 5 ? 0 : 5),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(Radii.input),
                        border: Border.all(color: active ? c.primary : c.line, width: active ? 2 : 1),
                      ),
                      child: Text(i < v.length ? v[i] : '', style: context.t.code.copyWith(fontSize: 22)),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ]),
    );
  }
}

// ================================================================ forgot password
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(text: prefs.get('last_email') as String? ?? '');
  final code = TextEditingController(), pw = TextEditingController(), pw2 = TextEditingController();
  bool sent = false, busy = false;
  String? error;

  Future<void> _send() async {
    if (_email(context, email.text) != null) return setState(() => error = context.s.invalid_email);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await _sb.auth.resetPasswordForEmail(email.text.trim().toLowerCase());
      setState(() => sent = true);
    } catch (x) {
      if (mounted) setState(() => error = authError(context, x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _reset() async {
    if (!form.currentState!.validate() || code.text.length != 6) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await _sb.auth.verifyOTP(type: OtpType.recovery, email: email.text.trim().toLowerCase(), token: code.text);
      await securePassword(pw.text);
      if (!mounted) return;
      toast(context, context.s.password_updated);
      ref.invalidate(profileProvider);
      context.go('/splash');
    } catch (x) {
      if (mounted) setState(() => error = authError(context, x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return _AuthFrame(
      title: s.forgot_pw.replaceAll('?', ''),
      back: true,
      children: [
        if (!sent) ...[
          TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: s.email, prefixIcon: const Icon(LucideIcons.mail, size: 20))),
          const SizedBox(height: 18),
          if (error != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error!, style: context.t.body(color: context.c.danger))),
          BusyButton(label: s.send_otp, busy: busy, onPressed: _send),
        ] else
          Form(
            key: form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SentTo(email: email.text.trim()),
              const SizedBox(height: 18),
              OtpBoxes(controller: code, onDone: () {}),
              const SizedBox(height: 18),
              PasswordField(controller: pw, label: s.new_password, validator: (v) => _pw(context, v)),
              const SizedBox(height: 14),
              PasswordField(
                  controller: pw2,
                  label: s.confirm_password,
                  action: TextInputAction.done,
                  validator: (v) => v != pw.text ? s.pw_mismatch : null),
              const SizedBox(height: 18),
              if (error != null)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error!, style: context.t.body(color: context.c.danger))),
              BusyButton(label: s.update_password, busy: busy, onPressed: _reset),
              TextButton(onPressed: busy ? null : _send, child: Text(s.resend)),
            ]),
          ),
      ],
    );
  }
}

// ================================================================ waiting / rejected / blocked
class WaitingScreen extends ConsumerWidget {
  const WaitingScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.c;
    final p = ref.watch(profileProvider).value;
    final settings = ref.watch(_settingsProvider).value ?? const {};
    final phone = settings['support_phone'] as String?;
    final wa = settings['support_whatsapp'] as String?;
    final (title, body, art) = switch (p?.status) {
      'rejected' => (s.acc_rejected, p?.rejectReason == null ? null : '${s.reason}: ${p!.rejectReason}', Art.noData(context)),
      'blocked' => (s.acc_blocked, null, Art.offline(context)),
      _ => (s.wait_approval, null, Art.clock(context)),
    };
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(profileProvider.notifier).refresh(),
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const Row(children: [Spacer(), LangChips()]),
            const SizedBox(height: 40),
            SizedBox(height: 160, child: art),
            const SizedBox(height: 24),
            Text(title, textAlign: TextAlign.center, style: context.t.body(size: 18, weight: FontWeight.w700)),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center, style: context.t.body(color: c.text2)),
            ],
            if (p?.status != 'rejected' && p?.status != 'blocked') ...[
              const SizedBox(height: 22),
              // where the customer is: account made ✓ → shop checking (now) → booking
              KCard(
                child: Column(children: [
                  _WaitStep(icon: LucideIcons.check, text: s.wait_step1, state: 2),
                  _WaitStep(icon: LucideIcons.store, text: s.wait_step2, state: 1),
                  _WaitStep(icon: LucideIcons.shoppingCart, text: s.wait_step3, state: 0, last: true),
                ]),
              ),
            ],
            if (p != null) ...[
              const SizedBox(height: 24),
              KCard(
                child: Column(children: [
                  InfoRow(s.owner_name, p.ownerName),
                  if (p.firmName != null) InfoRow(s.firm_name, p.firmName!),
                  InfoRow(s.email, p.email ?? ''),
                  InfoRow(s.account_type, p.requestedType == 'wholesale' ? s.wholesale : s.retail),
                ]),
              ),
            ],
            const SizedBox(height: 24),
            if (phone != null && phone.isNotEmpty)
              FilledButton.icon(
                onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                icon: const Icon(LucideIcons.phone, size: 18),
                label: Text(s.call_us),
              ),
            const SizedBox(height: 10),
            if (wa != null && wa.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://wa.me/${wa.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication),
                icon: const Icon(LucideIcons.messageCircle, size: 18),
                label: Text(s.whatsapp_us),
              ),
            const SizedBox(height: 10),
            TextButton(onPressed: () => signOut(ref), child: Text(s.logout)),
            // deleting the account must be possible in the app at any stage, also before the shop approves it
            if (p != null)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: c.danger),
                onPressed: () => context.push('/profile/delete'),
                icon: const Icon(LucideIcons.userX, size: 18),
                label: Text(s.delete_acc),
              ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              TextButton(onPressed: () => context.push('/page/privacy_policy'), child: Text(s.privacy_policy)),
              Text('·', style: context.t.label),
              TextButton(onPressed: () => context.push('/page/terms'), child: Text(s.terms)),
            ]),
          ]),
        ),
      ),
    );
  }
}

final _settingsProvider = FutureProvider<Map<String, dynamic>>((ref) => ref.read(apiProvider).publicSettings());
final publicSettingsProvider = _settingsProvider;

/// Settings with the policy texts, fetched only when a policy page opens.
final policyTextsProvider = FutureProvider<Map<String, dynamic>>((ref) => ref.read(apiProvider).publicSettings(full: true));

/// Shop name as the owner set it in the admin panel (Settings), or the build-time brand until it loads.
String shopName(WidgetRef ref) {
  final n = (ref.watch(publicSettingsProvider).value?['shop_name'] as String?)?.trim() ?? '';
  return n.isEmpty ? Env.brand : n;
}

// ================================================================ notification permission (PRD 6.2)
class NotificationPermissionScreen extends ConsumerWidget {
  const NotificationPermissionScreen({super.key});

  Future<void> _finish(BuildContext context, WidgetRef ref, bool ask) async {
    if (ask && await Push.requestPermission()) await Push.register(ref.read(apiProvider));
    await prefs.put('asked_push', true);
    if (context.mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Spacer(),
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle),
              child: Icon(LucideIcons.bellRing, size: 54, color: c.accent),
            ),
            const SizedBox(height: 28),
            Text(s.notif_perm_title, textAlign: TextAlign.center, style: context.t.screenHeading),
            const SizedBox(height: 12),
            Text(s.notif_perm_body, textAlign: TextAlign.center, style: context.t.body(size: 15, color: c.text2)),
            const Spacer(),
            SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(onPressed: () => _finish(context, ref, true), child: Text(s.allow_notifications))),
            const SizedBox(height: 8),
            TextButton(onPressed: () => _finish(context, ref, false), child: Text(s.not_now)),
          ]),
        ),
      ),
    );
  }
}

/// One line of the "what happens next" list while an account waits: done (2), now (1, gently pulsing) or later (0).
class _WaitStep extends StatelessWidget {
  const _WaitStep({required this.icon, required this.text, required this.state, this.last = false});
  final IconData icon;
  final String text;
  final int state;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final color = state == 2 ? c.success : (state == 1 ? c.accentStrong : c.muted);
    Widget dot = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: state == 0 ? c.surface2 : color.withValues(alpha: .14),
        border: Border.all(color: color, width: state == 1 ? 2 : 1),
      ),
      child: Icon(icon, size: 17, color: color),
    );
    if (state == 1 && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) dot = _Pulse(child: dot);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          dot,
          if (!last) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: state == 2 ? c.success : c.line)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 7, bottom: last ? 0 : 16),
            child: Text(text,
                style: context.t.body(size: 15, weight: state == 1 ? FontWeight.w700 : FontWeight.w500, color: state == 0 ? c.muted : c.text)),
          ),
        ),
      ]),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true, count: 6);
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: Tween(begin: .94, end: 1.06).animate(CurvedAnimation(parent: a, curve: Curves.easeInOut)), child: widget.child);
}
