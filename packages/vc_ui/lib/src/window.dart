import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';
import 'icons.dart';
import 'tokens.dart';

/// Opens the native window with our own title bar. Call before `runApp`.
/// On a laptop the wanted size can be taller than the screen, which would hide the title bar: there it opens maximised.
Future<void> vcOpenWindow({required String title, Size size = const Size(1440, 900), Size minimum = const Size(1080, 680)}) async {
  await windowManager.ensureInitialized();
  final screen = (await screenRetriever.getPrimaryDisplay()).visibleSize ?? size;
  final full = screen.width < size.width + 80 || screen.height < size.height + 40;
  if (full) size = Size(math.min(size.width, screen.width * .9), math.min(size.height, screen.height * .9));
  minimum = Size(math.min(minimum.width, size.width), math.min(minimum.height, size.height));
  await windowManager.waitUntilReadyToShow(
    WindowOptions(title: title, size: size, minimumSize: minimum, center: true, backgroundColor: Vc.canvas, titleBarStyle: TitleBarStyle.hidden, windowButtonVisibility: false),
    () async {
      if (full) await windowManager.maximize();
      await windowManager.show();
      await windowManager.focus();
    },
  );
}

/// Title bar shared by both programs: product mark, context in the middle, window buttons.
class VcTitleBar extends StatelessWidget {
  const VcTitleBar({super.key, required this.name, this.children = const [], this.trailing = const []});
  final String name;
  final List<Widget> children, trailing;
  static const height = 40.0;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        decoration: const BoxDecoration(color: Vc.surface1, border: Border(bottom: BorderSide(color: Vc.hairline))),
        child: Stack(
          children: [
            const Positioned.fill(child: _DragArea()),
            Row(
              children: [
                const SizedBox(width: 14),
                const IgnorePointer(child: VcMark(size: 20)),
                const SizedBox(width: 9),
                IgnorePointer(child: Text(name, style: VcType.tag)),
                const SizedBox(width: 12),
                ...children,
                const Spacer(),
                ...trailing,
                const SizedBox(width: 8),
                const _WindowButtons(),
              ],
            ),
          ],
        ),
      );
}

class _DragArea extends StatelessWidget {
  const _DragArea();
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (_) => windowManager.startDragging(),
        onDoubleTap: () async => await windowManager.isMaximized() ? windowManager.unmaximize() : windowManager.maximize(),
      );
}

class _WindowButtons extends StatefulWidget {
  const _WindowButtons();
  @override
  State<_WindowButtons> createState() => _WindowButtonsState();
}

class _WindowButtonsState extends State<_WindowButtons> with WindowListener {
  bool _max = false;
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((v) => mounted ? setState(() => _max = v) : null, onError: (_) {});
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _max = true);
  @override
  void onWindowUnmaximize() => setState(() => _max = false);

  @override
  Widget build(BuildContext context) => Row(
        children: [
          _WindowButton(VcIcons.windowMinimize, 'Yığ', windowManager.minimize),
          _WindowButton(_max ? VcIcons.windowRestore : VcIcons.windowMaximize, _max ? 'Kiçilt' : 'Böyüt', () => _max ? windowManager.unmaximize() : windowManager.maximize(), size: 13),
          _WindowButton(VcIcons.close, 'Bağla', windowManager.close, danger: true),
        ],
      );
}

class _WindowButton extends StatefulWidget {
  const _WindowButton(this.icon, this.label, this.onTap, {this.danger = false, this.size = 16});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final double size;
  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hot = false;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hot = true),
          onExit: (_) => setState(() => _hot = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: Vc.fast,
              width: 46,
              height: VcTitleBar.height,
              color: _hot ? (widget.danger ? const Color(0xFFB5403C) : Vc.surface3) : Colors.transparent,
              child: Icon(widget.icon, size: widget.size, color: _hot ? Vc.text : Vc.text2),
            ),
          ),
        ),
      );
}

/// Product mark: a valve body seen end-on with its stem, in brass.
class VcMark extends StatelessWidget {
  const VcMark({super.key, this.size = 24, this.color = Vc.brass, this.turn = 0});
  final double size;
  final Color color;
  final double turn;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarkPainter(color, turn));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color, this.turn);
  final Color color;
  final double turn;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.9..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color;
    canvas.drawPath(Path()..moveTo(2.5, 10)..lineTo(21.5, 21)..lineTo(21.5, 10)..lineTo(2.5, 21)..close(), line);
    canvas.drawLine(const Offset(12, 15.5), const Offset(12, 6), line);
    canvas.save();
    canvas.translate(12, 4);
    canvas.scale(math.cos(turn * math.pi * 2).abs().clamp(.25, 1), 1);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 12, height: 3.4), const Radius.circular(1.2)), fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color || old.turn != turn;
}
