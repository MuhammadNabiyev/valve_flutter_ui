import 'package:flutter/material.dart';
import 'tokens.dart';

/// Material provides behaviour, focus and semantics; every visible part is re-themed here.
ThemeData vcTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: Vc.brass,
      onPrimary: Vc.onBrass,
      secondary: Vc.brass,
      onSecondary: Vc.onBrass,
      surface: Vc.surface1,
      onSurface: Vc.text,
      onSurfaceVariant: Vc.text2,
      error: Vc.fault,
      onError: Vc.onBrass,
      outline: Vc.line,
      outlineVariant: Vc.hairline,
      surfaceTint: Colors.transparent,
    ),
  );
  const menuShape = RoundedRectangleBorder(borderRadius: Vc.radiusPanel, side: BorderSide(color: Vc.hairline));
  return base.copyWith(
    scaffoldBackgroundColor: Vc.canvas,
    canvasColor: Vc.surface2,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Vc.surface3,
    dividerTheme: const DividerThemeData(color: Vc.hairline, thickness: 1, space: 1),
    iconTheme: const IconThemeData(color: Vc.text2, size: 18),
    textTheme: base.textTheme
        .copyWith(
          bodyLarge: VcType.body,
          bodyMedium: VcType.body,
          bodySmall: VcType.small,
          titleMedium: VcType.strong,
          titleLarge: VcType.title,
          labelLarge: VcType.label,
          labelMedium: VcType.small,
          labelSmall: VcType.meta,
        )
        .apply(fontFamily: 'Archivo', package: 'axin'),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Vc.brass,
      selectionColor: Vc.brass.withValues(alpha: .32),
      selectionHandleColor: Vc.brass,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 450),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      textStyle: VcType.small.on(Vc.text),
      decoration: BoxDecoration(color: Vc.surface3, borderRadius: Vc.radius, border: Border.all(color: Vc.hairline)),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      crossAxisMargin: 3,
      mainAxisMargin: 3,
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged) ? Vc.line : Vc.line.withValues(alpha: .45)),
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Vc.surface2),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(Colors.black),
        elevation: WidgetStatePropertyAll(12),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    switchTheme: SwitchThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      trackOutlineWidth: const WidgetStatePropertyAll(1),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Vc.focus : (s.contains(WidgetState.selected) ? Vc.brass : Vc.line)),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Vc.brass : Vc.surface3),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Vc.onBrass : Vc.text2),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(2))),
      side: const BorderSide(color: Vc.line, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Vc.brass : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(Vc.onBrass),
      overlayColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Vc.focus.withValues(alpha: .25) : Colors.transparent),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Vc.brass, linearTrackColor: Vc.hairline, linearMinHeight: 2),
  );
}
