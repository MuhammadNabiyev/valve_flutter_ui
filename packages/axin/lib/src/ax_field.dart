import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'ax_drawing.dart';
import 'ax_live.dart';
import 'ax_model.dart';
import 'ax_theme.dart';

/// Renders of the 3D equipment models (packages/plant3d/stills), one sheet of frames per device.
/// The status light is a separate white mask, tinted with the state colour at run time.
class _Render {
  _Render(this.frames, this.lamp, this.glow);
  final ui.Image frames;
  final ui.Image? lamp, glow;

  static final _ready = <String, _Render>{};
  static final _loading = <String, Future<_Render>>{};

  static Future<ui.Image> _image(String name) async {
    ByteData data;
    try {
      data = await rootBundle.load('packages/axin/assets/field/$name.webp');
    } on FlutterError {
      data = await rootBundle.load('assets/field/$name.webp');
    }
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return (await codec.getNextFrame()).image;
  }

  static Future<_Render> load(String name) => _loading[name] ??= () async {
        final frames = await _image(name), lamp = await _image('${name}_lamp');
        // The glow is blurred once here instead of on every repaint.
        final rec = ui.PictureRecorder();
        Canvas(rec).drawImage(lamp, Offset.zero, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14));
        final glow = await rec.endRecording().toImage(lamp.width, lamp.height);
        return _ready[name] = _Render(frames, lamp, glow);
      }();
}

/// A real-looking valve whose stem, beacon and indicator stand where the feedback says.
class AxFieldValve extends StatelessWidget {
  const AxFieldValve({super.key, required this.live, this.style = AxValveStyle.gate, this.size = const Size(224, 212), this.theme = AxTheme.dark});
  final AxLive live;
  final AxValveStyle style;
  final Size size;
  final AxTheme theme;

  @override
  Widget build(BuildContext context) => _FieldAnimation(name: 'valve_${style.name}', columns: 7, frames: 21, pump: false, live: live, size: size, theme: theme);
}

/// A pump whose coupling turns with the reported speed.
class AxFieldPump extends StatelessWidget {
  const AxFieldPump({super.key, required this.live, this.size = const Size(224, 212), this.theme = AxTheme.dark});
  final AxLive live;
  final Size size;
  final AxTheme theme;

  @override
  Widget build(BuildContext context) => _FieldAnimation(name: 'pump', columns: 4, frames: 12, pump: true, live: live, size: size, theme: theme);
}

/// Still picture of a device kind, for palettes and empty states.
class AxEquipmentImage extends StatelessWidget {
  const AxEquipmentImage({super.key, required this.kind, this.props = const {}, this.size = 56});
  final AxKind kind;
  final Map<String, Object?> props;
  final double size;

  /// Kinds that are not a physical thing (zone, label, junction) have no picture.
  static String? nameOf(AxKind kind, Map<String, Object?> props) => switch (kind) {
        AxKind.valve => 'valve_${AxNode(id: '', kind: kind, props: props).valveStyle.name}',
        AxKind.terminal => props['role'] == 'sink' ? 'sink' : 'source',
        AxKind.pump || AxKind.tank || AxKind.filter || AxKind.exchanger || AxKind.sensor => kind.name,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final name = nameOf(kind, props);
    return SizedBox.square(
      dimension: size,
      child: name == null ? null : Image.asset('assets/field/icon_$name.webp', package: 'axin', filterQuality: FilterQuality.medium, excludeFromSemantics: true),
    );
  }
}

class _FieldAnimation extends StatefulWidget {
  const _FieldAnimation({required this.name, required this.columns, required this.frames, required this.pump, required this.live, required this.size, required this.theme});
  final String name;
  final int columns, frames;
  final bool pump;
  final AxLive live;
  final Size size;
  final AxTheme theme;
  @override
  State<_FieldAnimation> createState() => _FieldAnimationState();
}

class _FieldAnimationState extends State<_FieldAnimation> with TickerProviderStateMixin {
  late final position = AnimationController.unbounded(vsync: this, value: widget.live.position ?? 0);

  /// Turns of the coupling and seconds of the lamp pulse, both advanced only while something moves.
  final clock = ValueNotifier((turns: 0.0, seconds: 0.0));
  Duration _last = Duration.zero;
  late final Ticker ticker = createTicker((elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final l = widget.live, speed = widget.pump && l.running ? .5 + 1.3 * (l.speed ?? 1) : 0.0;
    clock.value = (turns: clock.value.turns + dt * speed, seconds: clock.value.seconds + dt);
  });
  late final Listenable repaint = Listenable.merge([position, clock]);
  bool reduced = false;
  _Render? render;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final name = widget.name;
    render = _Render._ready[name];
    if (render != null) return;
    _Render.load(name).then((r) {
      if (mounted && widget.name == name) setState(() => render = r);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) position.value = widget.live.position ?? 0;
    _sync();
  }

  @override
  void didUpdateWidget(_FieldAnimation old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) _load();
    if (old.live.position != widget.live.position) {
      if (reduced || old.live.position == null || widget.live.position == null) {
        position.value = widget.live.position ?? 0;
      } else {
        position.animateTo(widget.live.position!.clamp(0.0, 1.0), duration: const Duration(milliseconds: 180), curve: Curves.linear);
      }
    }
    _sync();
  }

  void _sync() {
    final l = widget.live;
    final animate = !reduced && l.online && (l.fault || l.motion != AxMotion.none || widget.pump && l.running);
    if (animate && !ticker.isActive) {
      _last = Duration.zero;
      ticker.start();
    }
    if (!animate && ticker.isActive) ticker.stop();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${widget.pump ? 'Nasos' : 'Klapan'}, ${widget.live.describe(widget.pump ? AxKind.pump : AxKind.valve)}',
        child: RepaintBoundary(
          child: CustomPaint(
            size: widget.size,
            painter: AxFieldPainter._(this, render, widget.live, widget.theme),
          ),
        ),
      );

  @override
  void dispose() {
    ticker.dispose();
    position.dispose();
    clock.dispose();
    super.dispose();
  }
}

class AxFieldPainter extends CustomPainter {
  AxFieldPainter._(this._state, this._render, this.live, this.theme) : super(repaint: _state.repaint);
  final _FieldAnimationState _state;
  final _Render? _render;
  final AxLive live;
  final AxTheme theme;
  double get position => _state.position.value;

  static const _grey = ColorFilter.matrix([.45, .4, .1, 0, 0, .2, .65, .1, 0, 0, .2, .4, .35, 0, 0, 0, 0, 0, .62, 0]);

  @override
  void paint(Canvas canvas, Size size) {
    final r = _render;
    if (r == null) return;
    final columns = _state.widget.columns, frames = _state.widget.frames;
    final w = r.frames.width / columns, h = r.frames.height / (frames / columns);
    final s = math.min(size.width / w, size.height / h);
    final to = Rect.fromCenter(center: size.center(Offset.zero), width: w * s, height: h * s);
    final known = live.online && (_state.widget.pump || live.position != null);
    void frame(int i, double alpha) {
      if (alpha <= 0) return;
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, alpha);
      if (!known) paint.colorFilter = _grey;
      canvas.drawImageRect(r.frames, Rect.fromLTWH(i % columns * w, (i ~/ columns) * h, w, h), to, paint);
    }

    if (_state.widget.pump) {
      frame((_state.clock.value.turns * frames).floor() % frames, 1);
    } else {
      // Between two rendered positions the next frame is laid over the previous one.
      final at = position.clamp(0.0, 1.0) * (frames - 1), i = at.floor();
      frame(i, 1);
      if (i < frames - 1) frame(i + 1, at - i);
    }
    if (known && r.lamp != null) {
      final lit = live.fault || live.motion != AxMotion.none;
      final wave = lit && !_state.reduced ? .7 + .3 * math.cos(_state.clock.value.seconds * math.pi * 2) : 1.0;
      final color = axStateColor(live, theme, pump: _state.widget.pump);
      final from = Rect.fromLTWH(0, 0, r.lamp!.width.toDouble(), r.lamp!.height.toDouble());
      Paint tint(double alpha) => Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(color.withValues(alpha: alpha), BlendMode.srcIn);
      // A closed valve or a standing pump is a fact, not a signal: its lamp does not shine around.
      if (color != theme.closed) canvas.drawImageRect(r.glow!, from, to, tint(.75 * wave)..blendMode = BlendMode.plus);
      canvas.drawImageRect(r.lamp!, from, to, tint(wave));
    }
    // Badges stand in the free corner beside the actuator, never on the equipment.
    var x = to.right - 22;
    final marks = [if (live.local) (theme.local, 'hand'), if (live.interlocked) (theme.interlocked, 'lock'), if (live.warning) (theme.warning, 'w')];
    x -= (marks.length - 1) * 20;
    for (final (color, mark) in marks) {
      axBadge(canvas, Offset(x + 8, to.top + 14), color, mark, theme);
      x += 20;
    }
  }

  @override
  bool shouldRepaint(AxFieldPainter old) => old._render != _render || old.live != live || old.theme != theme;
}
