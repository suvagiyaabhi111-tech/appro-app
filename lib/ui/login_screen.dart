import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/demo_data.dart';
import '../data/repository.dart';
import '../logic/format.dart';
import '../logic/links.dart';
import '../models/models.dart';
import 'account_menu.dart';
import 'scope.dart';
import 'setup_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The same sign-in screen for the owner and the workers: mobile number + PIN.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _mobile = TextEditingController();
  final _pin = TextEditingController();
  final _pinFocus = FocusNode();
  bool _showPin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // On first use there is no owner yet: offer to set up the owner's login.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).auth.refreshSetup();
    });
  }

  @override
  void dispose() {
    _mobile.dispose();
    _pin.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final t = context.t;
    final scope = AppScope.of(context);
    final language = context.lang;
    setState(() => _error = null);
    try {
      await scope.auth.signIn(mobile: _mobile.text, pin: _pin.text);
    } catch (e) {
      if (!mounted) return;
      // A sample login that no real account has: Google Play's reviewers.
      final openSample = scope.openSample;
      final sample = sampleLoginFor(_mobile.text, _pin.text);
      if (openSample != null && sample != null && e is AppException && e.error == AppError.wrongLogin) {
        openSample(sample, language);
        return;
      }
      final pinError = e is AppException && e.error == AppError.invalidPin;
      setState(() => _error = pinError ? t.errLoginPin : errorText(t, e));
    }
  }

  void _fill(DemoLogin login) {
    setState(() {
      _mobile.text = login.mobile;
      _pin.text = login.pin;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final language = context.language;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: headerOverlayStyle,
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.rust,
                  border: Border(bottom: BorderSide(color: AppColors.gold, width: 4)),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
                    child: Column(
                      children: [
                        Semantics(
                          label: 'APPRO Bath Accessories',
                          image: true,
                          child: Image.asset('assets/images/appro_logo.png', width: 230, fit: BoxFit.contain, excludeFromSemantics: true),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          t.tagline,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.goldSoft,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: lang == AppLanguage.en ? 1.5 : 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _LanguageToggle(value: lang, onChanged: (value) => language.value = value),
                    const SizedBox(height: 24),
                    FieldLabel(t.mobileLabel),
                    TextField(
                      controller: _mobile,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.telephoneNumberNational],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                      onSubmitted: (_) => _pinFocus.requestFocus(),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: 1),
                      decoration: InputDecoration(
                        hintText: t.mobileHint,
                        labelText: t.mobileLabel,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                    const SizedBox(height: 18),
                    FieldLabel(t.pinLabel),
                    TextField(
                      controller: _pin,
                      focusNode: _pinFocus,
                      obscureText: !_showPin,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(ownerPinLength)],
                      onSubmitted: (_) => _signIn(),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 6),
                      decoration: InputDecoration(
                        hintText: t.pinHint,
                        labelText: t.pinLabel,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        hintStyle: const TextStyle(letterSpacing: 0, fontSize: 16, fontWeight: FontWeight.w400, color: AppColors.muted),
                        suffixIcon: IconButton(
                          tooltip: _showPin ? t.hidePin : t.showPin,
                          onPressed: () => setState(() => _showPin = !_showPin),
                          icon: Icon(_showPin ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AppColors.muted),
                        ),
                      ),
                    ),
                    if (_error != null || context.watchAuth.loginEnded) ...[
                      const SizedBox(height: 14),
                      Semantics(
                        liveRegion: true,
                        child: NoteBox(text: _error ?? t.loginEnded, tone: NoteTone.warning),
                      ),
                    ],
                    const SizedBox(height: 22),
                    ActionButton(label: t.signIn, onPressed: _signIn),
                    const SizedBox(height: 14),
                    Text(
                      t.forgotPin,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted, fontSize: 15),
                    ),
                    if (context.watchAuth.needsOwnerSetup) ...[
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupScreen())),
                        icon: const Icon(Icons.storefront_outlined),
                        label: Text(t.setupLink, textAlign: TextAlign.center),
                      ),
                    ],
                    if (context.demo) ...[const SizedBox(height: 28), _DemoLogins(onPick: _fill)],
                    const SizedBox(height: 20),
                    Center(
                      child: TextButton(
                        onPressed: () => openWebPage(context, privacyPolicyUrl),
                        child: Text(
                          t.privacyPolicy,
                          style: const TextStyle(color: AppColors.muted, decoration: TextDecoration.underline),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle({required this.value, required this.onChanged});

  final AppLanguage value;
  final ValueChanged<AppLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(AppLanguage lang, String label) {
      final on = value == lang;
      return Expanded(
        child: Semantics(
          selected: on,
          inMutuallyExclusiveGroup: true,
          child: on
              ? FilledButton(onPressed: () => onChanged(lang), child: Text(label))
              : OutlinedButton(onPressed: () => onChanged(lang), child: Text(label)),
        ),
      );
    }

    return Row(children: [button(AppLanguage.gu, 'ગુજરાતી'), const SizedBox(width: 12), button(AppLanguage.en, 'English')]);
  }
}

class _DemoLogins extends StatelessWidget {
  const _DemoLogins({required this.onPick});

  final ValueChanged<DemoLogin> onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.goldSoft,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(color: AppColors.gold),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.demoTitle, style: Theme.of(context).textTheme.titleSmall),
          Text(t.demoBody, style: const TextStyle(fontSize: 14, color: AppColors.ink)),
          const SizedBox(height: 6),
          for (final login in demoLogins)
            Builder(
              builder: (context) {
                final user = repo.userById(login.userId);
                final name = user?.label(lang) ?? login.userId;
                final role = user?.isAdmin ?? false ? '${t.demoOwner} · ' : '';
                return Semantics(
                  button: true,
                  label: t.demoUse(name),
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => onPick(login),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$role$name', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                Text(
                                  '${displayMobile(login.mobile)} · ${t.pinLabel} ${login.pin}',
                                  style: const TextStyle(fontSize: 15, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
