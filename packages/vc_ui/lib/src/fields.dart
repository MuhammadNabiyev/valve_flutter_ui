import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'buttons.dart';
import 'icons.dart';
import 'tokens.dart';

const _edge = Color(0xFF465457);

/// Label above, control, then one line of help or error. Used by every form control.
class VcLabeled extends StatelessWidget {
  const VcLabeled({super.key, required this.label, required this.child, this.helper, this.error, this.trailing});
  final String label;
  final String? helper, error;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [Expanded(child: Text(label, style: VcType.small)), ?trailing]),
            ),
          child,
          if (error != null || helper != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Semantics(
                liveRegion: error != null,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (error != null) const Padding(padding: EdgeInsets.only(right: 5, top: 1), child: Icon(VcIcons.fault, size: 14, color: Vc.fault)),
                    Expanded(child: Text(error ?? helper!, style: VcType.meta.on(error != null ? Vc.fault : Vc.text3))),
                  ],
                ),
              ),
            ),
        ],
      );
}

class VcField extends StatefulWidget {
  const VcField({
    super.key,
    this.label = '',
    this.controller,
    this.initialValue,
    this.hint,
    this.helper,
    this.error,
    this.suffix,
    this.icon,
    this.obscure = false,
    this.autofocus = false,
    this.enabled = true,
    this.mono = false,
    this.onChanged,
    this.onSubmitted,
    this.onEditingDone,
    this.formatters,
    this.keyboard,
    this.focusNode,
    this.maxLength,
    this.autofill,
    this.trailing,
  });

  final String label;
  final TextEditingController? controller;
  final String? initialValue, hint, helper, error, suffix;
  final IconData? icon;
  final bool obscure, autofocus, enabled, mono;
  final ValueChanged<String>? onChanged, onSubmitted;

  /// Called when the field loses focus or Enter is pressed and the text has changed.
  final ValueChanged<String>? onEditingDone;
  final List<TextInputFormatter>? formatters;
  final TextInputType? keyboard;
  final FocusNode? focusNode;
  final int? maxLength;
  final Iterable<String>? autofill;
  final Widget? trailing;

  @override
  State<VcField> createState() => _VcFieldState();
}

class _VcFieldState extends State<VcField> {
  late final _own = widget.controller == null ? TextEditingController(text: widget.initialValue) : null;
  late final _ownFocus = widget.focusNode == null ? FocusNode() : null;
  TextEditingController get _c => widget.controller ?? _own!;
  FocusNode get _f => widget.focusNode ?? _ownFocus!;
  late bool _hidden = widget.obscure;
  late String _committed = _c.text;

  @override
  void initState() {
    super.initState();
    _f.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(VcField old) {
    super.didUpdateWidget(old);
    // A value changed from outside (undo, another selection) replaces the text unless the user is typing.
    if (_own != null && widget.initialValue != old.initialValue && !_f.hasFocus) {
      _own.text = widget.initialValue ?? '';
      _committed = _own.text;
    }
  }

  void _focusChanged() {
    if (_f.hasFocus) {
      _committed = _c.text;
    } else {
      _commit();
    }
  }

  void _commit() {
    if (_c.text == _committed) return;
    _committed = _c.text;
    widget.onEditingDone?.call(_c.text);
  }

  @override
  void dispose() {
    _f.removeListener(_focusChanged);
    _own?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.mono ? VcType.mono.copyWith(fontSize: 13, height: 1.3) : VcType.label.weight(400);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: Vc.radius, borderSide: BorderSide(color: c, width: w));
    final bad = widget.error != null;
    // The decorator is only as tall as its content, so the control height comes from the padding.
    final pad = (Vc.control - style.fontSize! * (style.height ?? 1.4)) / 2;
    return VcLabeled(
      label: widget.label,
      helper: widget.helper,
      error: widget.error,
      trailing: widget.trailing,
      child: SizedBox(
        height: Vc.control,
        child: Semantics(
          label: widget.label.isEmpty ? widget.hint : widget.label,
          child: TextField(
            controller: _c,
            focusNode: _f,
            autofocus: widget.autofocus,
            enabled: widget.enabled,
            obscureText: _hidden,
            style: style.on(widget.enabled ? Vc.text : Vc.text3),
            cursorWidth: 1.5,
            cursorHeight: 17,
            maxLength: widget.maxLength,
            buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
            keyboardType: widget.keyboard,
            inputFormatters: widget.formatters,
            autofillHints: widget.autofill,
            onChanged: widget.onChanged,
            onSubmitted: (v) {
              _commit();
              widget.onSubmitted?.call(v);
            },
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              isDense: true,
              visualDensity: VisualDensity.standard,
              filled: true,
              fillColor: widget.enabled ? Vc.canvas : Vc.surface2,
              hoverColor: Colors.transparent,
              hintText: widget.hint,
              hintStyle: style.on(Vc.text3.withValues(alpha: .8)),
              contentPadding: EdgeInsets.fromLTRB(widget.icon == null ? 11 : 0, pad, 11, pad),
              prefixIcon: widget.icon == null ? null : Icon(widget.icon, size: 16, color: Vc.text3),
              prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: Vc.control),
              suffixIconConstraints: const BoxConstraints(minHeight: Vc.control - 4),
              suffixIcon: widget.obscure
                  ? Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: VcIconButton(_hidden ? VcIcons.eye : VcIcons.eyeOff, tooltip: _hidden ? 'Şifrəni göstər' : 'Şifrəni gizlət', size: 28, iconSize: 16, onPressed: () => setState(() => _hidden = !_hidden)),
                    )
                  : widget.suffix == null
                      ? null
                      : Padding(padding: const EdgeInsets.only(left: 6, right: 11), child: Center(widthFactor: 1, child: Text(widget.suffix!, style: VcType.meta))),
              enabledBorder: border(bad ? Vc.fault : _edge),
              disabledBorder: border(Vc.hairline),
              focusedBorder: border(bad ? Vc.fault : Vc.brass, 1.5),
              border: border(_edge),
            ),
          ),
        ),
      ),
    );
  }
}

/// Number entry: accepts comma or point, commits on Enter or blur, keeps the value inside the limits.
class VcNumberField extends StatefulWidget {
  const VcNumberField({super.key, this.label = '', required this.value, required this.onChanged, this.min, this.max, this.decimals = 0, this.suffix, this.helper, this.error, this.hint, this.enabled = true, this.nullable = false, this.onSubmitted});
  final String label;
  final double? value;
  final ValueChanged<double?> onChanged;
  final double? min, max;
  final int decimals;
  final String? suffix, helper, error, hint;
  final bool enabled, nullable;
  final VoidCallback? onSubmitted;

  static String format(double? v, int decimals) {
    if (v == null) return '';
    final s = v.toStringAsFixed(decimals);
    return (decimals > 0 ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s).replaceAll('.', ',');
  }

  @override
  State<VcNumberField> createState() => _VcNumberFieldState();
}

class _VcNumberFieldState extends State<VcNumberField> {
  late final _c = TextEditingController(text: VcNumberField.format(widget.value, widget.decimals));
  final _f = FocusNode();

  @override
  void didUpdateWidget(VcNumberField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && !_f.hasFocus) _show(widget.value);
  }

  void _show(double? v) => _c.text = VcNumberField.format(v, widget.decimals);

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _done(String t) {
    final v = double.tryParse(t.trim().replaceAll(',', '.'));
    if (v == null) {
      if (widget.nullable && t.trim().isEmpty) {
        widget.onChanged(null);
      } else {
        _show(widget.value);
      }
      return;
    }
    final ok = v.clamp(widget.min ?? double.negativeInfinity, widget.max ?? double.infinity).toDouble();
    _show(ok);
    widget.onChanged(ok);
  }

  @override
  Widget build(BuildContext context) => VcField(
        controller: _c,
        focusNode: _f,
        label: widget.label,
        suffix: widget.suffix,
        helper: widget.helper,
        error: widget.error,
        hint: widget.hint,
        enabled: widget.enabled,
        keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true),
        formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
        onEditingDone: _done,
        onSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
      );
}

class VcOption<T> {
  const VcOption(this.value, this.label, {this.detail, this.leading});
  final T value;
  final String label;
  final String? detail;
  final Widget? leading;
}

/// Dropdown built on Material's MenuAnchor: arrows, Esc and screen readers come from there, the look is ours.
class VcSelect<T> extends StatefulWidget {
  const VcSelect({super.key, this.label = '', required this.value, required this.options, required this.onChanged, this.placeholder = 'Seçin', this.helper, this.error, this.enabled = true});
  final String label;
  final T? value;
  final List<VcOption<T>> options;
  final ValueChanged<T> onChanged;
  final String placeholder;
  final String? helper, error;
  final bool enabled;

  @override
  State<VcSelect<T>> createState() => _VcSelectState<T>();
}

class _VcSelectState<T> extends State<VcSelect<T>> {
  final _menu = MenuController();
  final _focus = FocusNode(debugLabel: 'VcSelect');
  final _search = TextEditingController();
  String _q = '';
  bool get _searchable => widget.options.length > 9;

  @override
  void dispose() {
    _focus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_menu.isOpen) return _menu.close();
    _search.clear();
    setState(() => _q = '');
    _menu.open();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.options.where((o) => o.value == widget.value).firstOrNull;
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final o in widget.options)
        if (q.isEmpty || '${o.label} ${o.detail ?? ''}'.toLowerCase().contains(q)) o,
    ];
    return VcLabeled(
      label: widget.label,
      helper: widget.helper,
      error: widget.error,
      child: LayoutBuilder(builder: (context, box) {
        final width = box.maxWidth;
        return MenuAnchor(
          controller: _menu,
          childFocusNode: _focus,
          alignmentOffset: const Offset(0, 4),
          onOpen: () => setState(() {}),
          onClose: () => setState(() {}),
          style: MenuStyle(
            minimumSize: WidgetStatePropertyAll(Size(width, 0)),
            maximumSize: WidgetStatePropertyAll(Size(width < 260 ? 320 : width, 320)),
          ),
          menuChildren: [
            if (_searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: SizedBox(width: width - 16, child: VcField(controller: _search, hint: 'Axtar', icon: VcIcons.search, autofocus: true, onChanged: (v) => setState(() => _q = v))),
              ),
            if (shown.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), child: Text('Heç nə tapılmadı', style: VcType.small.on(Vc.text3))),
            for (final o in shown)
              MenuItemButton(
                autofocus: !_searchable && o.value == widget.value,
                style: vcMenuItemStyle(selected: o.value == widget.value),
                leadingIcon: o.leading,
                trailingIcon: o.value == widget.value ? const Icon(VcIcons.check, size: 16, color: Vc.brass) : null,
                onPressed: () => widget.onChanged(o.value),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: o.detail == null ? 0 : 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [Text(o.label), if (o.detail != null) Text(o.detail!, style: VcType.meta)],
                  ),
                ),
              ),
          ],
          builder: (context, controller, _) => Semantics(
            button: true,
            label: widget.label,
            value: current?.label ?? widget.placeholder,
            child: TextButton(
              focusNode: _focus,
              onPressed: widget.enabled ? _toggle : null,
              style: ButtonStyle(
                animationDuration: Vc.fast,
                fixedSize: const WidgetStatePropertyAll(Size.fromHeight(Vc.control)),
                minimumSize: const WidgetStatePropertyAll(Size(0, Vc.control)),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const WidgetStatePropertyAll(EdgeInsets.only(left: 11, right: 8)),
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Vc.surface2 : (s.contains(WidgetState.hovered) ? const Color(0xFF12181A) : Vc.canvas)),
                textStyle: WidgetStatePropertyAll(VcType.label.weight(400)),
                foregroundColor: WidgetStatePropertyAll(current == null || !widget.enabled ? Vc.text3 : Vc.text),
                shape: WidgetStateProperty.resolveWith(
                  (s) => RoundedRectangleBorder(
                    borderRadius: Vc.radius,
                    side: widget.error != null
                        ? const BorderSide(color: Vc.fault)
                        : _menu.isOpen || s.contains(WidgetState.focused)
                            ? const BorderSide(color: Vc.brass, width: 1.5)
                            : BorderSide(color: widget.enabled ? _edge : Vc.hairline),
                  ),
                ),
              ),
              child: Row(
                children: [
                  if (current?.leading != null) Padding(padding: const EdgeInsets.only(right: 8), child: current!.leading),
                  Expanded(child: Text(current?.label ?? widget.placeholder, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  AnimatedRotation(turns: _menu.isOpen ? .5 : 0, duration: Vc.panel, curve: Vc.ease, child: const Icon(VcIcons.down, size: 16, color: Vc.text3)),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// A switch with its meaning written next to it.
class VcSwitch extends StatelessWidget {
  const VcSwitch({super.key, required this.label, required this.value, required this.onChanged, this.helper});
  final String label;
  final String? helper;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(label, style: VcType.label.weight(400)), if (helper != null) Text(helper!, style: VcType.meta)],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(height: 24, width: 40, child: FittedBox(child: Switch(value: value, onChanged: onChanged))),
              ],
            ),
          ),
        ),
      );
}

class VcCheck extends StatelessWidget {
  const VcCheck({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(dimension: 20, child: Checkbox(value: value, onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false))),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: VcType.small)),
            ],
          ),
        ),
      );
}

/// Measured value and requested value on one scale. Material's Slider gives keyboard and semantics;
/// the track draws what the plant reports, the pointer is only what the operator asks for.
class VcSetpoint extends StatelessWidget {
  const VcSetpoint({super.key, required this.actual, required this.target, required this.onChanged, this.onChangeEnd, this.color = Vc.open});
  final double? actual; // 0..1, null = unknown
  final double target; // 0..1
  final ValueChanged<double>? onChanged, onChangeEnd;
  final Color color;

  @override
  Widget build(BuildContext context) => SliderTheme(
        data: SliderThemeData(
          trackHeight: 10,
          trackShape: _SetpointTrack(actual, color),
          thumbShape: const _SetpointThumb(),
          overlayShape: SliderComponentShape.noOverlay,
          tickMarkShape: SliderTickMarkShape.noTickMark,
          thumbColor: Vc.brass,
          disabledThumbColor: Vc.line,
        ),
        child: SizedBox(
          height: 44,
          child: Slider(
            value: target.clamp(0, 1),
            divisions: 100,
            semanticFormatterCallback: (v) => '${(v * 100).round()} faiz',
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      );
}

class _SetpointTrack extends SliderTrackShape {
  const _SetpointTrack(this.actual, this.color);
  final double? actual;
  final Color color;

  @override
  Rect getPreferredRect({required RenderBox parentBox, Offset offset = Offset.zero, required SliderThemeData sliderTheme, bool isEnabled = false, bool isDiscrete = false}) =>
      Rect.fromLTWH(offset.dx + 8, offset.dy + 17, parentBox.size.width - 16, sliderTheme.trackHeight!);

  @override
  void paint(PaintingContext context, Offset offset, {required RenderBox parentBox, required SliderThemeData sliderTheme, required Animation<double> enableAnimation, required Offset thumbCenter, Offset? secondaryOffset, bool isEnabled = false, bool isDiscrete = false, required TextDirection textDirection}) {
    final r = getPreferredRect(parentBox: parentBox, offset: offset, sliderTheme: sliderTheme);
    final c = context.canvas;
    final body = RRect.fromRectAndRadius(r, const Radius.circular(2));
    c.drawRRect(body, Paint()..color = Vc.canvas);
    if (actual != null && actual! > 0) {
      c.save();
      c.clipRRect(body);
      c.drawRect(Rect.fromLTWH(r.left, r.top, r.width * actual!.clamp(0, 1), r.height), Paint()..color = color.withValues(alpha: .75));
      c.restore();
    }
    c.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _edge,
    );
    final tick = Paint()
      ..color = Vc.line
      ..strokeWidth = 1;
    for (var i = 0; i <= 10; i++) {
      final x = r.left + r.width * i / 10;
      c.drawLine(Offset(x, r.bottom + 5), Offset(x, r.bottom + (i % 5 == 0 ? 11 : 8)), tick);
    }
  }
}

class _SetpointThumb extends SliderComponentShape {
  const _SetpointThumb();
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(16, 26);

  @override
  void paint(PaintingContext context, Offset center, {required Animation<double> activationAnimation, required Animation<double> enableAnimation, required bool isDiscrete, required TextPainter labelPainter, required RenderBox parentBox, required SliderThemeData sliderTheme, required TextDirection textDirection, required double value, required double textScaleFactor, required Size sizeWithOverflow}) {
    final c = context.canvas;
    final x = center.dx, y = center.dy;
    final color = Color.lerp(sliderTheme.disabledThumbColor, sliderTheme.thumbColor, enableAnimation.value)!;
    final p = Path()
      ..moveTo(x - 6, y - 18)
      ..lineTo(x + 6, y - 18)
      ..lineTo(x + 6, y - 12)
      ..lineTo(x, y - 6)
      ..lineTo(x - 6, y - 12)
      ..close();
    c.drawPath(p, Paint()..color = color);
    c.drawLine(
      Offset(x, y - 7),
      Offset(x, y + 6),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
    if (activationAnimation.value > 0) {
      c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Vc.focus.withValues(alpha: activationAnimation.value),
      );
    }
  }
}
