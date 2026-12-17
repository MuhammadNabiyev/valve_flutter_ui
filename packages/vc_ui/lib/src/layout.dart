import 'package:flutter/material.dart';
import 'tokens.dart';

/// One continuous bar with a bottom rule; replaces app bars and card headers.
class VcToolbar extends StatelessWidget {
  const VcToolbar({super.key, required this.children, this.height = 52, this.padding = const EdgeInsets.symmetric(horizontal: 16), this.color = Vc.surface1, this.top = false});
  final List<Widget> children;
  final double height;
  final EdgeInsets padding;
  final Color color;
  final bool top;
  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: padding,
        decoration: BoxDecoration(color: color, border: top ? const Border(top: BorderSide(color: Vc.hairline)) : const Border(bottom: BorderSide(color: Vc.hairline))),
        child: Row(children: children),
      );
}

class VcRule extends StatelessWidget {
  const VcRule({super.key, this.height = 20, this.gap = 10});
  final double height, gap;
  @override
  Widget build(BuildContext context) => Container(width: 1, height: height, margin: EdgeInsets.symmetric(horizontal: gap), color: Vc.hairline);
}

/// A titled block in an inspector or a settings page, separated by a rule instead of a card.
class VcSection extends StatelessWidget {
  const VcSection({super.key, this.title, required this.children, this.trailing, this.first = false, this.gap = 12, this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 16)});
  final String? title;
  final List<Widget> children;
  final Widget? trailing;
  final bool first;
  final double gap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: first ? null : const BoxDecoration(border: Border(top: BorderSide(color: Vc.hairline))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [Expanded(child: Text(title!, style: VcType.strong)), ?trailing]),
              ),
            for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: gap), c],
          ],
        ),
      );
}

class VcFact extends StatelessWidget {
  const VcFact(this.label, this.value, {super.key, this.color, this.mono = false, this.child});
  final String label, value;
  final Color? color;
  final bool mono;
  final Widget? child;
  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(label, style: VcType.small.on(Vc.text3)),
            const SizedBox(width: 16),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: child ?? Text(value, textAlign: TextAlign.right, style: (mono ? VcType.mono : VcType.label.weight(500)).on(color ?? Vc.text)),
              ),
            ),
          ],
        ),
      );
}

/// Hoverable, focusable list row. The whole row is the target.
class VcRow extends StatefulWidget {
  const VcRow({super.key, required this.child, this.onTap, this.onDoubleTap, this.selected = false, this.height = Vc.row, this.padding = const EdgeInsets.symmetric(horizontal: 16), this.rule = true, this.semanticLabel, this.accent});
  final Widget child;
  final VoidCallback? onTap, onDoubleTap;
  final bool selected, rule;
  final double? height;
  final EdgeInsets padding;
  final String? semanticLabel;
  final Color? accent;
  @override
  State<VcRow> createState() => _VcRowState();
}

class _VcRowState extends State<VcRow> {
  bool _hover = false, _focus = false;
  @override
  Widget build(BuildContext context) {
    final tap = widget.onTap;
    final bg = widget.selected ? Vc.tint(Vc.brass, .11) : (_hover && tap != null ? Vc.surface2 : (widget.accent == null ? Colors.transparent : Vc.tint(widget.accent!, .07)));
    final body = AnimatedContainer(
      duration: Vc.fast,
      height: widget.height,
      padding: widget.padding,
      foregroundDecoration: _focus ? BoxDecoration(border: Border.all(color: Vc.focus, width: 1.5)) : null,
      decoration: BoxDecoration(color: bg, border: widget.rule ? const Border(bottom: BorderSide(color: Vc.hairline)) : null),
      child: widget.child,
    );
    if (tap == null) return body;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => tap())},
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: tap, onDoubleTap: widget.onDoubleTap, child: body),
      ),
    );
  }
}
