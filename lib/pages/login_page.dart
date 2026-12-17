import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/api.dart';
import '../core/session.dart';
import 'entry_frame.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final _name = TextEditingController(text: context.read<Session>().lastUsername);
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _busy = false;
  ApiException? _error;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Session>().signIn(_name.text, _password.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      if (e.field != 'username') {
        _passwordFocus.requestFocus();
        _password.selection = TextSelection(baseOffset: 0, extentOffset: _password.text.length);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final e = _error;
    final general = e != null && e.field != 'username' && e.field != 'password';
    return EntryFrame(
      title: 'Daxil olun',
      intro: 'Hesabınız yoxdursa, onu zavodun admini yaradır və müvəqqəti şifrə verir.',
      footer: Row(
        children: [
          const Icon(VcIcons.network, size: 15, color: Vc.text3),
          const SizedBox(width: 8),
          Expanded(child: Text(s.server.replaceFirst('http://', ''), style: VcType.mono.on(Vc.text3), overflow: TextOverflow.ellipsis)),
          VcLink('Dəyiş', onTap: s.changeServer),
        ],
      ),
      children: [
        if (general || s.notice != null) ...[
          VcNotice(tone: general ? VcTone.bad : VcTone.info, text: general ? e.message : s.notice!),
          const SizedBox(height: 16),
        ],
        VcField(
          label: 'İstifadəçi adı',
          controller: _name,
          autofocus: _name.text.isEmpty,
          autofill: const [AutofillHints.username],
          error: e?.field == 'username' ? e!.message : null,
          onSubmitted: (_) => _passwordFocus.requestFocus(),
        ),
        const SizedBox(height: 16),
        VcField(
          label: 'Şifrə',
          controller: _password,
          focusNode: _passwordFocus,
          autofocus: _name.text.isNotEmpty,
          obscure: true,
          autofill: const [AutofillHints.password],
          error: e?.field == 'password' ? e!.message : null,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        VcCheck(label: 'Bu kompüterdə yadda saxla', value: s.remember, onChanged: (v) => setState(() => s.remember = v)),
        const SizedBox(height: 20),
        VcButton.primary('Daxil ol', expand: true, height: 38, busy: _busy, onPressed: _submit),
      ],
    );
  }
}

/// Müvəqqəti şifrə ilə girən istifadəçi öz şifrəsini qoymadan davam edə bilmir.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key});
  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    return EntryFrame(
      title: 'Öz şifrənizi qoyun',
      intro: 'Müvəqqəti şifrə yalnız ilk giriş üçündür. Yeni şifrəni admin də görə bilmir.',
      footer: Align(alignment: Alignment.centerLeft, child: VcLink('Başqa hesabla daxil ol', onTap: s.signOut)),
      children: const [PasswordForm(currentLabel: 'Müvəqqəti şifrə', action: 'Yadda saxla və davam et')],
    );
  }
}

class PasswordForm extends StatefulWidget {
  const PasswordForm({super.key, this.currentLabel = 'Cari şifrə', required this.action, this.onDone});
  final String currentLabel, action;
  final VoidCallback? onDone;
  @override
  State<PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<PasswordForm> {
  final _c = TextEditingController(), _n = TextEditingController(), _r = TextEditingController();
  bool _busy = false;
  String? _currentError, _newError, _repeatError;

  @override
  void dispose() {
    _c.dispose();
    _n.dispose();
    _r.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _currentError = _c.text.isEmpty ? 'Şifrəni yazın.' : null;
      _newError = _n.text.length < 8 ? 'Ən azı 8 simvol olmalıdır.' : null;
      _repeatError = _newError == null && _n.text != _r.text ? 'Şifrələr eyni deyil.' : null;
    });
    if (_currentError != null || _newError != null || _repeatError != null) return;
    setState(() => _busy = true);
    try {
      await context.read<Session>().changePassword(_c.text, _n.text);
      widget.onDone?.call();
    } on ApiException catch (e) {
      if (mounted) setState(() => e.message.startsWith('Yeni') ? _newError = e.message : _currentError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VcField(label: widget.currentLabel, controller: _c, obscure: true, autofocus: true, error: _currentError),
          const SizedBox(height: 16),
          VcField(label: 'Yeni şifrə', controller: _n, obscure: true, error: _newError, helper: 'Ən azı 8 simvol.'),
          const SizedBox(height: 16),
          VcField(label: 'Yeni şifrə, bir də', controller: _r, obscure: true, error: _repeatError, onSubmitted: (_) => _submit()),
          const SizedBox(height: 20),
          VcButton.primary(widget.action, expand: true, height: 38, busy: _busy, onPressed: _submit),
        ],
      );
}
