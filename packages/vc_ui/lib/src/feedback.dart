import 'dart:async';
import 'package:flutter/material.dart';
import 'buttons.dart';
import 'icons.dart';
import 'tokens.dart';

enum VcTone { info, good, warning, bad }

extension VcToneLook on VcTone {
  Color get color => switch (this) { VcTone.info => Vc.moving, VcTone.good => Vc.open, VcTone.warning => Vc.warning, VcTone.bad => Vc.fault };
  IconData get icon => switch (this) { VcTone.info => VcIcons.info, VcTone.good => VcIcons.check, VcTone.warning => VcIcons.warning, VcTone.bad => VcIcons.fault };
}

class _Toast {
  _Toast(this.id, this.tone, this.message, this.detail);
  final int id;
  final VcTone tone;
  final String message;
  final String? detail;
  bool leaving = false;
}

/// Short confirmations at the bottom centre, clear of the navigation and the inspector. Errors stay longer.
class VcToasts extends StatefulWidget {
  const VcToasts({super.key, required this.child});
  final Widget child;

  static final _key = GlobalKey<_VcToastsState>();
  static Widget host({required Widget child}) => VcToasts(key: _key, child: child);
  static void show(String message, {VcTone tone = VcTone.info, String? detail}) => _key.currentState?._add(tone, message, detail);
  static void error(Object e) => show(e.toString(), tone: VcTone.bad);

  @override
  State<VcToasts> createState() => _VcToastsState();
}

class _VcToastsState extends State<VcToasts> {
  final _items = <_Toast>[];
  final _timers = <int, Timer>{};
  int _n = 0;

  void _add(VcTone tone, String message, String? detail) {
    final same = _items.where((t) => t.message == message && !t.leaving).firstOrNull;
    if (same != null) return _arm(same);
    final t = _Toast(_n++, tone, message, detail);
    setState(() => _items.add(t));
    if (_items.length > 4) _remove(_items.first);
    _arm(t);
  }

  void _arm(_Toast t) {
    _timers[t.id]?.cancel();
    _timers[t.id] = Timer(Duration(seconds: t.tone == VcTone.bad ? 8 : 4), () => _remove(t));
  }

  void _remove(_Toast t) {
    if (!mounted || t.leaving) return;
    _timers.remove(t.id)?.cancel();
    setState(() => t.leaving = true);
    Timer(Vc.panel, () => mounted ? setState(() => _items.remove(t)) : null);
  }

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          widget.child,
          Positioned(
            left: 0,
            right: 0,
            bottom: 20,
            // The host sits above the navigator, so it brings its own material and has no overlay for tooltips.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final t in _items) _ToastView(key: ValueKey(t.id), toast: t, onClose: () => _remove(t))],
              ),
            ),
          ),
        ],
      );
}

class _ToastView extends StatelessWidget {
  const _ToastView({super.key, required this.toast, required this.onClose});
  final _Toast toast;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: toast.leaving ? 0 : 1),
        duration: Vc.panel,
        curve: Vc.ease,
        builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, (1 - t) * 10), child: child)),
        child: Semantics(
          liveRegion: true,
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            constraints: const BoxConstraints(minWidth: 260, maxWidth: 440),
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            decoration: BoxDecoration(color: Vc.surface3, borderRadius: Vc.radiusPanel, border: Border.all(color: const Color(0xFF465457)), boxShadow: Vc.lift),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(toast.tone.icon, size: 18, color: toast.tone.color),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [Text(toast.message, style: VcType.label.weight(400)), if (toast.detail != null) Text(toast.detail!, style: VcType.meta)],
                  ),
                ),
                const SizedBox(width: 8),
                VcIconButton(VcIcons.close, tooltip: 'Bağla', silent: true, size: 26, iconSize: 15, onPressed: onClose),
              ],
            ),
          ),
        ),
      );
}

/// A message that belongs to the page: PLC offline, unpublished design, stale data.
class VcNotice extends StatelessWidget {
  const VcNotice({super.key, required this.tone, required this.text, this.actions = const [], this.icon, this.flush = false});
  final VcTone tone;
  final String text;
  final List<Widget> actions;
  final IconData? icon;

  /// Full-width strip without side borders or radius.
  final bool flush;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: EdgeInsets.fromLTRB(flush ? 16 : 12, 5, 8, 5),
          constraints: const BoxConstraints(minHeight: 40),
          decoration: BoxDecoration(
            color: Color.alphaBlend(Vc.tint(tone.color, .1), Vc.surface1),
            borderRadius: flush ? null : Vc.radius,
            border: flush ? Border(bottom: BorderSide(color: Vc.tint(tone.color, .35))) : Border.all(color: Vc.tint(tone.color, .35)),
          ),
          child: Row(
            children: [
              Icon(icon ?? tone.icon, size: 18, color: tone.color),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: VcType.small.on(Vc.text))),
              for (final a in actions) Padding(padding: const EdgeInsets.only(left: 8), child: a),
            ],
          ),
        ),
      );
}

/// Empty and failed pages: what this place is for and the one thing to do next.
class VcEmpty extends StatelessWidget {
  const VcEmpty({super.key, required this.title, required this.text, this.action, this.art});
  final String title, text;
  final Widget? action, art;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (art != null) Padding(padding: const EdgeInsets.only(bottom: 20), child: art),
                Text(title, style: VcType.section),
                const SizedBox(height: 6),
                Text(text, style: VcType.body),
                if (action != null) Padding(padding: const EdgeInsets.only(top: 20), child: action),
              ],
            ),
          ),
        ),
      );
}

/// Loading placeholder in the shape of the rows that will arrive.
class VcSkeleton extends StatefulWidget {
  const VcSkeleton({super.key, this.rows = 8});
  final int rows;
  @override
  State<VcSkeleton> createState() => _VcSkeletonState();
}

class _VcSkeletonState extends State<VcSkeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Yüklənir',
        child: FadeTransition(
          opacity: Tween(begin: .45, end: 1.0).animate(_c),
          child: ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: widget.rows,
            itemBuilder: (context, i) => Container(
              height: Vc.row,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Vc.hairline))),
              child: Row(
                children: [
                  for (final f in [2, 5, 3])
                    Expanded(
                      flex: f,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(widthFactor: .45 + (i * 7 + f * 3) % 5 * .09, child: Container(height: 9, decoration: const BoxDecoration(color: Vc.surface3, borderRadius: Vc.radius))),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}
