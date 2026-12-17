import 'package:axin/axin.dart';
import 'package:flutter/widgets.dart';

/// Colour, spacing, radius and motion tokens. The palette itself lives in [AxTheme].
abstract final class Vc {
  static const ax = AxTheme.dark;

  static const canvas = Color(0xFF0E1213);
  static const surface1 = Color(0xFF161B1C);
  static const surface2 = Color(0xFF1E2526);
  static const surface3 = Color(0xFF293133);
  static const hairline = Color(0xFF2C3638);
  static const line = Color(0xFF6E7F81);

  static const text = Color(0xFFE9EDE9);
  static const text2 = Color(0xFFB7C2C1);
  static const text3 = Color(0xFF94A2A3);

  static const brass = Color(0xFFD3BC86);
  static const brassHover = Color(0xFFE3D0A2);
  static const onBrass = Color(0xFF15191A);
  static const focus = Color(0xFFE9EDE9);

  static const open = Color(0xFF6CCB9F);
  static const closed = Color(0xFF8B999B);
  static const moving = Color(0xFF86C5EA);
  static const warning = Color(0xFFF0A340);
  static const fault = Color(0xFFF4716C);
  static const offline = Color(0xFF94A2A3);
  static const local = Color(0xFFC3AEDD);
  static const interlocked = Color(0xFFD9A27A);

  static const radius = BorderRadius.all(Radius.circular(3));
  static const radiusPanel = BorderRadius.all(Radius.circular(4));

  static const row = 36.0;
  static const control = 34.0;

  static const fast = Duration(milliseconds: 100);
  static const panel = Duration(milliseconds: 160);
  static const ease = Cubic(0.2, 0, 0, 1);

  static const lift = [BoxShadow(color: Color(0x73000000), offset: Offset(0, 12), blurRadius: 32)];

  /// A state colour laid over a surface, strong enough to see and weak enough to read on.
  static Color tint(Color c, [double amount = .12]) => c.withValues(alpha: amount);
}

/// Type scale. Archivo is a variable font, so weight and width are set through its axes.
abstract final class VcType {
  static TextStyle _t(double size, double weight, Color color, {double width = 100, double? height, double? spacing}) => TextStyle(
        fontFamily: 'Archivo',
        package: 'axin',
        fontSize: size,
        height: height,
        letterSpacing: spacing,
        color: color,
        fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static final meta = _t(12, 400, Vc.text3, height: 1.35);
  static final small = _t(13, 400, Vc.text2, height: 1.4);
  static final label = _t(13, 500, Vc.text, height: 1.3);
  static final body = _t(14, 400, Vc.text2, height: 1.5);
  static final strong = _t(14, 600, Vc.text, height: 1.4);
  static final section = _t(16, 600, Vc.text, width: 108, height: 1.25);
  static final title = _t(20, 600, Vc.text, width: 112, height: 1.2, spacing: -.1);
  static final hero = _t(32, 600, Vc.text, width: 108, height: 1.05, spacing: -.4);

  /// Equipment codes: engraved nameplate voice.
  static final tag = _t(13, 600, Vc.text, width: 112, height: 1.3);

  static const mono = TextStyle(fontFamily: 'JetBrainsMono', package: 'axin', fontSize: 12.5, height: 1.5, color: Vc.text2);
}

extension VcTextStyle on TextStyle {
  TextStyle on(Color c) => copyWith(color: c);
  TextStyle weight(double w) => copyWith(
        fontVariations: [
          FontVariation('wght', w),
          for (final v in fontVariations ?? const <FontVariation>[])
            if (v.axis != 'wght') v,
        ],
      );
}
