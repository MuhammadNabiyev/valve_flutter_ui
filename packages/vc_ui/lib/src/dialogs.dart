import 'package:flutter/material.dart';
import 'buttons.dart';
import 'icons.dart';
import 'tokens.dart';

Future<T?> showVcDialog<T>(BuildContext context, WidgetBuilder builder, {bool dismissible = true}) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierLabel: 'Bağla',
      barrierColor: const Color(0xB3080B0C),
      transitionDuration: Vc.panel,
      transitionBuilder: (context, a, _, child) {
        final t = CurvedAnimation(parent: a, curve: Vc.ease, reverseCurve: Curves.easeIn);
        return FadeTransition(opacity: t, child: ScaleTransition(scale: Tween(begin: .985, end: 1.0).animate(t), child: child));
      },
      pageBuilder: (context, _, _) => SafeArea(child: Center(child: Material(type: MaterialType.transparency, child: builder(context)))),
    );

class VcDialog extends StatelessWidget {
  const VcDialog({super.key, required this.title, required this.child, this.actions = const [], this.leading, this.width = 460, this.onClose, this.padding = const EdgeInsets.fromLTRB(24, 4, 24, 24)});
  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? leading;
  final double width;
  final VoidCallback? onClose;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          namesRoute: true,
          label: title,
          child: Container(
            width: width,
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height - 64),
            decoration: BoxDecoration(color: Vc.surface2, borderRadius: Vc.radiusPanel, border: Border.all(color: Vc.hairline), boxShadow: Vc.lift),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 12, 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(title, style: VcType.section)),
                      VcIconButton(VcIcons.close, tooltip: 'Bağla', onPressed: onClose ?? () => Navigator.of(context).maybePop()),
                    ],
                  ),
                ),
                Flexible(child: SingleChildScrollView(padding: padding, child: child)),
                if (actions.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
                    child: Row(
                      children: [
                        ?leading,
                        const Spacer(),
                        for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), a],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// True when the user confirms. [consequence] says what will happen, not "are you sure".
Future<bool> vcConfirm(BuildContext context, {required String title, required String consequence, required String action, bool danger = false, IconData? icon}) async =>
    await showVcDialog<bool>(
      context,
      (context) => VcDialog(
        title: title,
        width: 420,
        actions: [
          VcButton('İmtina', kind: VcButtonKind.quiet, onPressed: () => Navigator.pop(context, false)),
          VcButton(action, icon: icon, kind: danger ? VcButtonKind.danger : VcButtonKind.primary, autofocus: !danger, onPressed: () => Navigator.pop(context, true)),
        ],
        child: Text(consequence, style: VcType.body),
      ),
    ) ??
    false;
