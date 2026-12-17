import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'ax_controller.dart';
import 'ax_drawing.dart';
import 'ax_model.dart';
import 'ax_router.dart';
import 'ax_scene.dart';
import 'ax_theme.dart';

part 'ax_interaction.dart';
part 'ax_overlay.dart';

class _RepaintSignal extends ChangeNotifier {
  void emit() => notifyListeners();
}

class AxDiagram extends StatefulWidget {
  final AxController controller;
  final AxTheme theme;
  final bool transparent, showGrid, fitOnFirstLayout, showFlow;
  final AxViewport? externalViewport;
  final bool? reducedMotion;
  final void Function(AxNode node)? onTapNode, onDoubleTapNode;
  final void Function(Offset plan)? onTapEmpty;
  final void Function(AxNode?)? onHoverNode;
  const AxDiagram(
      {super.key,
      required this.controller,
      this.theme = AxTheme.dark,
      this.transparent = false,
      this.externalViewport,
      this.showGrid = true,
      this.onTapNode,
      this.onDoubleTapNode,
      this.onTapEmpty,
      this.onHoverNode,
      this.fitOnFirstLayout = true,
      this.reducedMotion,
      this.showFlow = true});
  @override
  State<AxDiagram> createState() => _AxDiagramState();
}

class _AxDiagramState extends State<AxDiagram>
    with TickerProviderStateMixin, _AxInteraction {
  @override
  AxController get controller => widget.controller;
  @override
  AxViewport get camera => widget.externalViewport ?? controller.viewport;
  @override
  bool get external => widget.externalViewport != null;
  @override
  late AxScene scene;
  final _clock = ValueNotifier(0.0);
  @override
  final overlay = _RepaintSignal();
  late Ticker _ticker;
  late Listenable _flowRepaint;
  final _focus = FocusNode(debugLabel: 'AxDiagram');
  bool _laidOut = false, _reduced = false;
  double _timeBase = 0;
  Offset? _dropPointer;
  void _trackPointer(PointerEvent event) {
    if (event is PointerDownEvent ||
        event is PointerMoveEvent ||
        event is PointerHoverEvent) {
      _dropPointer = event.position;
    }
  }

  AxMode? _previousMode;
  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_trackPointer);
    _ticker = createTicker(
        (elapsed) => _clock.value = _timeBase + elapsed.inMicroseconds / 1e6);
    _attach();
  }

  void _attach() {
    scene = AxScene(controller, widget.theme, widget.transparent);
    controller.addListener(_changed);
    controller.liveChanges.addListener(_syncTicker);
    _flowRepaint = Listenable.merge([scene, _clock]);
    _changed();
  }

  void _detach() {
    controller.removeListener(_changed);
    controller.liveChanges.removeListener(_syncTicker);
    scene.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = widget.reducedMotion ?? MediaQuery.disableAnimationsOf(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(AxDiagram old) {
    super.didUpdateWidget(old);
    if (old.controller != controller) {
      old.controller.removeListener(_changed);
      old.controller.liveChanges.removeListener(_syncTicker);
      scene.dispose();
      _laidOut = false;
      _attach();
    }
    _reduced = widget.reducedMotion ?? MediaQuery.disableAnimationsOf(context);
    scene.configure(widget.theme, widget.transparent, camera.scale);
    _syncTicker();
  }

  void _changed() {
    if (_previousMode != controller.mode) {
      boundary = controller.mode == AxMode.boundary
          ? controller.document.boundary.toList()
          : [];
      boundaryIndex = null;
      _previousMode = controller.mode;
    }
    scene.configure(widget.theme, widget.transparent, camera.scale);
    _syncTicker();
    overlay.emit();
  }

  void _syncTicker() {
    final animate = !_reduced &&
        scene.animates &&
        (widget.showFlow ||
            controller.live.values
                .any((l) => l.running || l.motion.name != 'none'));
    if (animate && !_ticker.isActive) {
      _timeBase = _clock.value;
      _ticker.start();
    }
    if (!animate && _ticker.isActive) _ticker.stop();
  }

  @override
  void tapNode(AxNode node, bool doubleTap) {
    if (doubleTap) {
      widget.onDoubleTapNode?.call(node);
    } else {
      widget.onTapNode?.call(node);
    }
  }

  @override
  void tapEmpty(Offset plan) => widget.onTapEmpty?.call(plan);
  @override
  void hoverNode(AxNode? node) => widget.onHoverNode?.call(node);
  @override
  void focus() => _focus.requestFocus();
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final size = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 800,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 600);
        if (controller.attachSize(size)) {
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => mounted ? setState(() {}) : null);
        }
        if (!_laidOut) {
          _laidOut = true;
          if (widget.fitOnFirstLayout && !external) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) controller.fit(animate: false);
            });
          }
        }
        scene.configure(widget.theme, widget.transparent, camera.scale);
        final layers = SizedBox.fromSize(
            size: size,
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(
                  child: _StaticCanvas(
                      scene: scene,
                      camera: () => camera,
                      grid: widget.showGrid)),
              RepaintBoundary(
                  child: IgnorePointer(
                      child: CustomPaint(
                          painter: AxFlowPainter(scene, () => camera, _clock,
                              reduced: _reduced,
                              showFlow: widget.showFlow,
                              repaint: _flowRepaint)))),
              RepaintBoundary(
                  child: IgnorePointer(
                      child: CustomPaint(painter: _OverlayPainter(this)))),
            ]));
        return _HitRegion(
            test: (p) => !external || scene.hit(camera.toPlan(p), camera.scale),
            child: Focus(
                focusNode: _focus,
                onKeyEvent: keyEvent,
                child: MouseRegion(
                    cursor: controller.mode == AxMode.boundary
                        ? SystemMouseCursors.precise
                        : SystemMouseCursors.basic,
                    onHover: hover,
                    onExit: (_) {
                      hovered = null;
                      hoverNode(null);
                      overlay.emit();
                    },
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: down,
                      onPointerMove: move,
                      onPointerUp: up,
                      onPointerCancel: (_) => cancel(),
                      onPointerSignal: (event) {
                        if (external || event is! PointerScrollEvent) return;
                        GestureBinding.instance.pointerSignalResolver
                            .register(event, (event) {
                          final e = event as PointerScrollEvent;
                          controller.zoomBy(math.exp(-e.scrollDelta.dy * .0015),
                              focal: e.localPosition);
                        });
                      },
                      onPointerPanZoomStart: (e) {
                        if (!external) {
                          panZoomStart = camera;
                          panZoomPoint = e.localPosition;
                        }
                      },
                      onPointerPanZoomUpdate: (e) {
                        if (!external && panZoomStart != null) {
                          final initial = panZoomStart!,
                              s = (initial.scale * e.scale).clamp(.08, 8.0);
                          controller.setViewport(AxViewport(
                              scale: s,
                              offset: panZoomPoint +
                                  e.pan -
                                  initial.toPlan(panZoomPoint) * s));
                        }
                      },
                      onPointerPanZoomEnd: (_) {
                        panZoomStart = null;
                      },
                      child: DragTarget<AxNode>(
                          onWillAcceptWithDetails: (_) =>
                              controller.mode == AxMode.edit,
                          onAcceptWithDetails: (details) {
                            final box = context.findRenderObject() as RenderBox,
                                p = snap(camera.toPlan(box.globalToLocal(
                                    _dropPointer ?? details.offset)));
                            final n = details.data
                                .copyWith(id: controller.newId(), position: p);
                            controller.addNode(n);
                            controller.select([n.id]);
                          },
                          builder: (context, candidates, rejected) => layers),
                    ))));
      });
  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackPointer);
    _detach();
    _ticker.dispose();
    _clock.dispose();
    overlay.dispose();
    _focus.dispose();
    super.dispose();
  }
}

class _StaticCanvas extends LeafRenderObjectWidget {
  final AxScene scene;
  final AxViewport Function() camera;
  final bool grid;
  const _StaticCanvas(
      {required this.scene, required this.camera, required this.grid});
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _StaticRender(scene, camera, grid);
  @override
  void updateRenderObject(BuildContext context, _StaticRender renderObject) =>
      renderObject.configure(scene, camera, grid);
}

class _StaticRender extends RenderCustomPaint {
  AxScene scene;
  AxViewport Function() camera;
  bool grid;
  _StaticRender(this.scene, this.camera, this.grid)
      : super(painter: AxStaticPainter(scene, camera, grid: grid));
  void configure(AxScene next, AxViewport Function() view, bool dots) {
    if (attached) scene.removeListener(_refresh);
    scene = next;
    camera = view;
    grid = dots;
    if (attached) scene.addListener(_refresh);
    _refresh();
  }

  void _refresh() {
    painter = AxStaticPainter(scene, camera, grid: grid);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    scene.addListener(_refresh);
  }

  @override
  void detach() {
    scene.removeListener(_refresh);
    super.detach();
  }
}

class _HitRegion extends SingleChildRenderObjectWidget {
  final bool Function(Offset) test;
  const _HitRegion({required this.test, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _HitRender(test);
  @override
  void updateRenderObject(BuildContext context, _HitRender renderObject) {
    renderObject.test = test;
  }
}

class _HitRender extends RenderProxyBox {
  bool Function(Offset) test;
  _HitRender(this.test);
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      test(position) && super.hitTest(result, position: position);
}
