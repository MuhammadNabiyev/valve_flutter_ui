import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/session.dart';

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  List<User>? _users;
  ApiException? _error;
  Api get _api => context.read<Session>().api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final j = await _api.get('/users');
      if (!mounted) return;
      setState(() {
        _users = [for (final u in j['users'] as List) User.fromJson(u as Json)];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      VcToasts.show(done, tone: VcTone.good);
      await _load();
    } on ApiException catch (e) {
      VcToasts.error(e);
    }
  }

  Future<void> _register() async {
    await showVcDialog<void>(context, (_) => _RegisterDialog(api: _api));
    await _load();
  }

  Future<void> _reset(User u) async {
    final ok = await vcConfirm(context, title: '${u.username}: yeni şifrə', consequence: 'İndiki şifrə dərhal işləməyəcək və istifadəçi bütün kompüterlərdən çıxarılacaq. Ona yeni müvəqqəti şifrə verəcəksiniz.', action: 'Yeni şifrə yarat', icon: VcIcons.key);
    if (!ok || !mounted) return;
    try {
      final j = await _api.post('/users/${u.id}/reset-password');
      if (mounted) await showVcDialog<void>(context, (_) => _PasswordReady(username: u.username, password: j['temporaryPassword'] as String), dismissible: false);
      await _load();
    } on ApiException catch (e) {
      VcToasts.error(e);
    }
  }

  Future<void> _remove(User u) async {
    final ok = await vcConfirm(context, title: '${u.username} silinsin?', consequence: 'Hesab silinir və bu adla bir daha daxil olmaq olmur. Etdiyi əməliyyatlar jurnalda qalır.', action: 'Hesabı sil', danger: true, icon: VcIcons.delete);
    if (ok) await _run(() => _api.delete('/users/${u.id}'), 'Hesab silindi');
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().user;
    final users = _users;
    return Column(
      children: [
        VcToolbar(children: [
          Text('İstifadəçilər', style: VcType.section),
          const SizedBox(width: 12),
          if (users != null) Text('${users.length}', style: VcType.small.on(Vc.text3)),
          const Spacer(),
          VcButton.primary('İstifadəçi yarat', icon: VcIcons.add, onPressed: _register),
        ]),
        Expanded(
          child: _error != null && users == null
              ? VcEmpty(title: 'Siyahı yüklənmədi', text: _error!.message, action: VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: _load))
              : users == null
                  ? const VcSkeleton()
                  : VcTable<User>(
                      rows: users,
                      rowKey: (u) => u.id,
                      rowHeight: 44,
                      initialSort: 0,
                      columns: [
                        VcColumn('İstifadəçi', flex: 3, sortKey: (u) => u.username.toLowerCase(), (u) => Row(children: [
                              Flexible(child: Text(u.username, style: VcType.label.on(u.active ? Vc.text : Vc.text3), overflow: TextOverflow.ellipsis)),
                              if (u.id == me?.id) Padding(padding: const EdgeInsets.only(left: 8), child: Text('siz', style: VcType.meta)),
                            ])),
                        VcColumn('Rol', width: 170, sortKey: (u) => u.role.index, (u) => u.id == me?.id
                            ? Text(u.role.label)
                            : SizedBox(
                                width: 140,
                                child: VcSelect<Role>(
                                  value: u.role,
                                  options: [for (final r in Role.values) VcOption(r, r.label)],
                                  onChanged: (r) => r == u.role ? null : _run(() => _api.patch('/users/${u.id}', {'role': r.name}), '${u.username}: ${r.label}'),
                                ),
                              )),
                        VcColumn('Vəziyyət', width: 190, sortKey: (u) => '${u.active}${u.mustChangePassword}', (u) => !u.active
                            ? const VcBadge('Bağlanıb', color: Vc.text3)
                            : u.mustChangePassword
                                ? const VcBadge('Şifrəsini dəyişməyib', color: Vc.warning)
                                : Text('Aktiv', style: VcType.small)),
                        VcColumn('Son giriş', width: 170, sortKey: (u) => u.lastLoginAt?.millisecondsSinceEpoch ?? 0, (u) => Text(u.lastLoginAt == null ? 'Hələ girməyib' : Fmt.stamp(u.lastLoginAt))),
                        VcColumn('Yaradan', flex: 2, (u) => Text('${u.createdBy ?? '—'}${u.createdAt == null ? '' : ', ${Fmt.date(u.createdAt!)}'}')),
                        VcColumn('', width: 52, (u) => u.id == me?.id
                            ? const SizedBox()
                            : VcMenu(
                                items: [
                                  VcMenuItem('Yeni şifrə ver', icon: VcIcons.key, () => _reset(u)),
                                  VcMenuItem(u.active ? 'Girişi bağla' : 'Girişi aç', icon: u.active ? VcIcons.lock : VcIcons.open, () => _run(() => _api.patch('/users/${u.id}', {'active': !u.active}), u.active ? '${u.username} üçün giriş bağlandı' : '${u.username} üçün giriş açıldı')),
                                  null,
                                  VcMenuItem('Hesabı sil', icon: VcIcons.delete, danger: true, () => _remove(u)),
                                ],
                                builder: (context, toggle, open) => VcIconButton(VcIcons.more, tooltip: '${u.username} üçün əməliyyatlar', size: 30, selected: open, onPressed: toggle),
                              )),
                      ],
                    ),
        ),
      ],
    );
  }
}

/// Qeydiyyatı admin edir: ad + rol. Müvəqqəti şifrəni server yaradır və yalnız bir dəfə göstərir.
class _RegisterDialog extends StatefulWidget {
  const _RegisterDialog({required this.api});
  final Api api;
  @override
  State<_RegisterDialog> createState() => _RegisterDialogState();
}

class _RegisterDialogState extends State<_RegisterDialog> {
  final _name = TextEditingController();
  Role _role = Role.user;
  bool _busy = false;
  bool? _available;
  String? _error, _password;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _typed(String v) {
    _debounce?.cancel();
    setState(() {
      _available = null;
      _error = null;
    });
    if (v.trim().length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final j = await widget.api.post('/auth/check-username', {'username': v.trim()});
        if (mounted && _name.text == v) setState(() => _available = j['available'] as bool);
      } on ApiException catch (e) {
        if (mounted) setState(() => _error = e.message);
      }
    });
  }

  Future<void> _submit() async {
    if (_name.text.trim().length < 3) return setState(() => _error = 'İstifadəçi adı ən azı 3 simvol olmalıdır.');
    setState(() => _busy = true);
    try {
      final j = await widget.api.post('/auth/register', {'username': _name.text.trim(), 'role': _role.name});
      if (mounted) setState(() => _password = j['temporaryPassword'] as String);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_password != null) return _PasswordReady(username: _name.text.trim(), password: _password!);
    return VcDialog(
      title: 'İstifadəçi yarat',
      actions: [
        VcButton('İmtina', kind: VcButtonKind.quiet, onPressed: () => Navigator.pop(context)),
        VcButton.primary('Hesab yarat', busy: _busy, onPressed: _available == false ? null : _submit),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VcField(
            label: 'İstifadəçi adı',
            controller: _name,
            autofocus: true,
            hint: 'ad.soyad',
            onChanged: _typed,
            onSubmitted: (_) => _submit(),
            error: _error ?? (_available == false ? 'Bu ad artıq var.' : null),
            helper: _available == true ? 'Bu ad boşdur.' : null,
          ),
          const SizedBox(height: 20),
          Text('Rol', style: VcType.small),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(border: Border.all(color: Vc.hairline), borderRadius: Vc.radiusPanel),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final r in Role.values)
                  VcRow(
                    height: null,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    rule: r != Role.values.last,
                    selected: r == _role,
                    onTap: () => setState(() => _role = r),
                    semanticLabel: '${r.label}. ${r.description}',
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.label, style: VcType.label), const SizedBox(height: 2), Text(r.description, style: VcType.meta)])),
                        SizedBox(width: 24, child: r == _role ? const Icon(VcIcons.check, size: 17, color: Vc.brass) : null),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PasswordReady extends StatefulWidget {
  const _PasswordReady({required this.username, required this.password});
  final String username, password;
  @override
  State<_PasswordReady> createState() => _PasswordReadyState();
}

class _PasswordReadyState extends State<_PasswordReady> {
  bool _copied = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.password;
    final grouped = [for (var i = 0; i < p.length; i += 4) p.substring(i, i + 4 > p.length ? p.length : i + 4)].join(' ');
    return VcDialog(
      title: 'Müvəqqəti şifrə',
      width: 420,
      actions: [VcButton.primary('Bağla', onPressed: () => Navigator.pop(context))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Bu şifrəni "${widget.username}" adlı istifadəçiyə verin. Pəncərə bağlanandan sonra bir daha göstərilmir. İlk girişdə öz şifrəsini qoyacaq.', style: VcType.body),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            decoration: BoxDecoration(color: Vc.canvas, borderRadius: Vc.radius, border: Border.all(color: const Color(0xFF465457))),
            child: Row(
              children: [
                Expanded(child: SelectableText(grouped, style: VcType.mono.copyWith(fontSize: 20, color: Vc.text))),
                VcButton(_copied ? 'Köçürüldü' : 'Köçür', icon: _copied ? VcIcons.check : VcIcons.copy, kind: VcButtonKind.quiet, onPressed: () {
                  Clipboard.setData(ClipboardData(text: p));
                  setState(() => _copied = true);
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
