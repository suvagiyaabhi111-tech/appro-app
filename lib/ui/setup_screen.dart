import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/repository.dart';
import '../logic/format.dart';
import '../models/models.dart';
import 'scope.dart';
import 'widgets.dart';

/// First use only: creates the owner's login. Workers are added later from
/// the owner's phone.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _nameEn = TextEditingController();
  final _nameGu = TextEditingController();
  final _mobile = TextEditingController();
  final _pin = TextEditingController();
  final _pinAgain = TextEditingController();
  late AppLanguage _language = AppScope.of(context).language.value;
  String? _error;

  @override
  void dispose() {
    _nameEn.dispose();
    _nameGu.dispose();
    _mobile.dispose();
    _pin.dispose();
    _pinAgain.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final t = context.t;
    final auth = context.auth;
    final navigator = Navigator.of(context);
    setState(() => _error = null);
    try {
      if (!isValidPin(_pin.text, length: ownerPinLength)) throw const AppException(AppError.invalidPin);
      if (_pin.text != _pinAgain.text) throw const AppException(AppError.pinMismatch);
      await auth.setUpOwner(nameEn: _nameEn.text, nameGu: _nameGu.text, mobile: _mobile.text, pin: _pin.text, language: _language);
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      final pinError = e is AppException && e.error == AppError.invalidPin;
      setState(() => _error = pinError ? t.errOwnerPin : errorText(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    InputDecoration box(String label, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint, floatingLabelBehavior: FloatingLabelBehavior.never);
    const pinStyle = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 6);
    final pinFormat = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(ownerPinLength)];

    return Scaffold(
      appBar: AppHeader(title: t.setupTitle),
      body: AutofillGroup(
        child: ListView(
          padding: pagePadding,
          children: [
            const SizedBox(height: 12),
            Text(t.setupIntro, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 18),
            FieldLabel(t.nameLabel),
            TextField(
              controller: _nameEn,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              decoration: box(t.nameLabel),
            ),
            const SizedBox(height: 16),
            FieldLabel(t.nameGuLabel),
            TextField(
              controller: _nameGu,
              decoration: box(t.nameGuLabel, hint: t.optional),
            ),
            const SizedBox(height: 16),
            FieldLabel(t.mobileLabel),
            TextField(
              controller: _mobile,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')), LengthLimitingTextInputFormatter(15)],
              decoration: box(t.mobileLabel, hint: t.mobileHint),
            ),
            const SizedBox(height: 16),
            FieldLabel(t.ownerPinLabel, help: t.ownerPinHelp),
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: pinFormat,
              style: pinStyle,
              decoration: box(t.ownerPinLabel),
            ),
            const SizedBox(height: 16),
            FieldLabel(t.pinAgainLabel),
            TextField(
              controller: _pinAgain,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: pinFormat,
              style: pinStyle,
              onSubmitted: (_) => _create(),
              decoration: box(t.pinAgainLabel),
            ),
            const SizedBox(height: 16),
            FieldLabel(t.appLanguage),
            ChoiceBoxes<AppLanguage>(
              options: const [(AppLanguage.en, 'English'), (AppLanguage.gu, 'ગુજરાતી')],
              value: _language,
              onChanged: (l) => setState(() => _language = l),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Semantics(
                liveRegion: true,
                child: NoteBox(text: _error!, tone: NoteTone.warning),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        children: [ActionButton(label: t.setupCreate, onPressed: _create)],
      ),
    );
  }
}
