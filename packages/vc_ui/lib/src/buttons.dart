import 'package:flutter/material.dart';
import 'icons.dart';
import 'tokens.dart';

enum VcButtonKind { primary, normal, quiet, danger }

class VcButton extends StatelessWidget {
  const VcButton(this.label, {super.key, this.icon, required this.onPressed, this.kind = VcButtonKind.normal, this.busy = false, this.expand = false, this.tooltip, this.height = Vc.control, this.color, this.autofocus = false});

  const VcButton.primary(this.label, {super.key, this.icon, required this.onPressed, this.busy = false, this.expand = false, this.tooltip, this.height = Vc.control, this.autofocus = false})
      : kind = VcButtonKind.primary,
        color = null;

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VcButtonKind kind;
  final bool busy, expand, autofocus;
  final String? tooltip;
  final double height;

  /// Icon tint, for actions that lead to a known state (open, close).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final (bg, hover, fg, border) = switch (kind) {
      VcButtonKind.primary => (Vc.brass, Vc.brassHover, Vc.onBrass, Colors.transparent),
      VcButtonKind.normal => (Vc.surface3, const Color(0xFF343E40), Vc.text, const Color(0xFF465457)),
      VcButtonKind.quiet => (Colors.transparent, Vc.surface3, Vc.text2, Colors.transparent),
      VcButtonKind.danger => (Vc.tint(Vc.fault, .14), Vc.tint(Vc.fault, .24), Vc.fault, Vc.tint(Vc.fault, .55)),
    };
    final disabled = onPressed == null && !busy;
    Widget child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          Padding(padding: const EdgeInsets.only(right: 8), child: SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 1.6, color: fg)))
        else if (icon != null)
          Padding(padding: const EdgeInsets.only(right: 8), child: Icon(icon, size: 17, color: disabled ? null : color)),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false)),
      ],
    );
    child = TextButton(
      autofocus: autofocus,
      onPressed: busy ? () {} : onPressed,
      style: ButtonStyle(
        animationDuration: Vc.fast,
        minimumSize: WidgetStatePropertyAll(Size(0, height)),
        fixedSize: WidgetStatePropertyAll(Size.fromHeight(height)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: kind == VcButtonKind.quiet || expand ? 10 : 14)),
        textStyle: WidgetStatePropertyAll(VcType.label.weight(kind == VcButtonKind.primary ? 600 : 500)),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Vc.text3.withValues(alpha: .6) : (kind == VcButtonKind.quiet && s.contains(WidgetState.hovered) ? Vc.text : fg)),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Vc.text3.withValues(alpha: .6) : fg),
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return kind == VcButtonKind.quiet ? Colors.transparent : Vc.surface2;
          if (s.contains(WidgetState.pressed)) return Color.lerp(hover, Vc.canvas, .18);
          return s.contains(WidgetState.hovered) ? hover : bg;
        }),
        shape: WidgetStateProperty.resolveWith(
          (s) => RoundedRectangleBorder(
            borderRadius: Vc.radius,
            side: s.contains(WidgetState.focused)
                ? const BorderSide(color: Vc.focus, width: 2)
                : BorderSide(color: s.contains(WidgetState.disabled) ? (kind == VcButtonKind.quiet ? Colors.transparent : Vc.hairline) : border),
          ),
        ),
      ),
      child: child,
    );
    return tooltip == null ? child : Tooltip(message: tooltip!, child: child);
  }
}

class VcIconButton extends StatelessWidget {
  const VcIconButton(this.icon, {super.key, required this.tooltip, required this.onPressed, this.selected = false, this.size = Vc.control, this.iconSize = 18, this.color, this.filled = false, this.silent = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected, filled;

  /// The label is still read out, but no tooltip floats: needed outside an [Overlay].
  final bool silent;
  final double size, iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        label: silent ? tooltip : null,
        child: IconButton(
          icon: Icon(icon, size: iconSize),
          tooltip: silent ? null : tooltip,
          onPressed: onPressed,
          style: ButtonStyle(
            animationDuration: Vc.fast,
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            minimumSize: WidgetStatePropertyAll(Size.square(size)),
            fixedSize: WidgetStatePropertyAll(Size.square(size)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            foregroundColor: WidgetStateProperty.resolveWith((s) {
              if (s.contains(WidgetState.disabled)) return Vc.text3.withValues(alpha: .45);
              if (selected) return Vc.brass;
              return color ?? (s.contains(WidgetState.hovered) ? Vc.text : Vc.text2);
            }),
            backgroundColor: WidgetStateProperty.resolveWith((s) {
              if (selected) return Vc.tint(Vc.brass, s.contains(WidgetState.hovered) ? .2 : .13);
              if (s.contains(WidgetState.disabled)) return filled ? Vc.surface2 : Colors.transparent;
              return s.contains(WidgetState.hovered) ? Vc.surface3 : (filled ? Vc.surface2 : Colors.transparent);
            }),
            shape: WidgetStateProperty.resolveWith(
              (s) => RoundedRectangleBorder(borderRadius: Vc.radius, side: s.contains(WidgetState.focused) ? const BorderSide(color: Vc.focus, width: 2) : BorderSide.none),
            ),
          ),
        ),
      );
}

class VcSegment<T> {
  const VcSegment(this.value, this.label, {this.icon, this.count});
  final T value;
  final String label;
  final IconData? icon;
  final int? count;
}

/// Two to five exclusive choices that are worth seeing at once.
class VcSegmented<T> extends StatelessWidget {
  const VcSegmented({super.key, required this.segments, required this.value, required this.onChanged, this.expand = false, this.height = Vc.control});
  final List<VcSegment<T>> segments;
  final T value;
  final ValueChanged<T>? onChanged;
  final bool expand;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: Vc.canvas, borderRadius: Vc.radiusPanel, border: Border.all(color: Vc.hairline)),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (final s in segments)
              if (expand) Expanded(child: _segment(s)) else _segment(s),
          ],
        ),
      );

  Widget _segment(VcSegment<T> s) {
    final on = s.value == value;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: TextButton(
        onPressed: onChanged == null ? null : () => onChanged!(s.value),
        style: ButtonStyle(
          animationDuration: Vc.fast,
          minimumSize: const WidgetStatePropertyAll(Size.zero),
          fixedSize: WidgetStatePropertyAll(Size.fromHeight(height - 6)),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          textStyle: WidgetStatePropertyAll(VcType.label),
          foregroundColor: WidgetStateProperty.resolveWith((st) => on || st.contains(WidgetState.hovered) ? Vc.text : Vc.text3),
          backgroundColor: WidgetStatePropertyAll(on ? Vc.surface3 : Colors.transparent),
          shape: WidgetStateProperty.resolveWith(
            (st) => RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(2)), side: st.contains(WidgetState.focused) ? const BorderSide(color: Vc.focus, width: 2) : BorderSide.none),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (s.icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(s.icon, size: 16, color: on ? Vc.brass : null)),
            Flexible(child: Text(s.label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis)),
            if (s.count != null) Padding(padding: const EdgeInsets.only(left: 7), child: Text('${s.count}', style: VcType.meta.on(on ? Vc.text2 : Vc.text3))),
          ],
        ),
      ),
    );
  }
}

/// The "..." menu and other small action menus.
class VcMenuItem {
  const VcMenuItem(this.label, this.onTap, {this.icon, this.danger = false, this.hint});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool danger;
  final String? hint;
}

class VcMenu extends StatelessWidget {
  const VcMenu({super.key, required this.items, required this.builder, this.alignEnd = true, this.minWidth = 200});
  final List<VcMenuItem?> items;
  final Widget Function(BuildContext context, VoidCallback toggle, bool open) builder;
  final bool alignEnd;
  final double minWidth;

  @override
  Widget build(BuildContext context) => MenuAnchor(
        alignmentOffset: const Offset(0, 4),
        style: MenuStyle(alignment: alignEnd ? AlignmentDirectional.bottomStart : AlignmentDirectional.bottomStart),
        menuChildren: [
          for (final i in items)
            if (i == null)
              const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Divider())
            else
              MenuItemButton(
                onPressed: i.onTap,
                style: vcMenuItemStyle(color: i.danger ? Vc.fault : null),
                leadingIcon: i.icon == null ? null : Icon(i.icon, size: 17),
                trailingIcon: i.hint == null ? null : Text(i.hint!, style: VcType.meta),
                child: ConstrainedBox(constraints: BoxConstraints(minWidth: minWidth - 60), child: Text(i.label)),
              ),
        ],
        builder: (context, controller, _) => builder(context, () => controller.isOpen ? controller.close() : controller.open(), controller.isOpen),
      );
}

ButtonStyle vcMenuItemStyle({Color? color, bool selected = false}) => ButtonStyle(
      visualDensity: VisualDensity.standard,
      minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      textStyle: WidgetStatePropertyAll(VcType.label.weight(selected ? 600 : 400)),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Vc.text3.withValues(alpha: .55) : (color ?? Vc.text)),
      iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Vc.text3.withValues(alpha: .55) : (color ?? Vc.text2)),
      backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) || s.contains(WidgetState.focused) ? Vc.surface3 : Colors.transparent),
      shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
    );

/// Text link inside a sentence or a form.
class VcLink extends StatefulWidget {
  const VcLink(this.label, {super.key, required this.onTap, this.icon, this.color});
  final String label;
  final IconData? icon;
  final Color? color;
  final VoidCallback onTap;
  @override
  State<VcLink> createState() => _VcLinkState();
}

class _VcLinkState extends State<VcLink> {
  bool _hot = false;
  Color get ink => widget.color ?? (_hot ? Vc.brassHover : Vc.brass);
  @override
  Widget build(BuildContext context) => Semantics(
        link: true,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (v) => setState(() => _hot = v),
          onShowFocusHighlight: (v) => setState(() => _hot = v),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
          child: GestureDetector(
            onTap: widget.onTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(widget.icon, size: 14, color: ink)),
                Flexible(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.small.on(ink).copyWith(decoration: _hot ? TextDecoration.underline : null, decorationColor: ink))),
              ],
            ),
          ),
        ),
      );
}

const kVcCloseIcon = VcIcons.close;
