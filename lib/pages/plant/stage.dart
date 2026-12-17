import 'package:axin/axin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:plant3d/plant3d.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../../core/geo.dart';
import '../../core/models.dart';
import '../../core/plant_controller.dart';
import '../../map/base_map.dart';

/// Zavoda baxmağın üç yolu. Hamısında eyni sənəd, eyni seçim, eyni canlı vəziyyət.
enum StageView {
  solid('3D', VcIcons.solid),
  plan('Sxem', VcIcons.plan),
  map('Xəritə', VcIcons.map);

  const StageView(this.label, this.icon);
  final String label;
  final IconData icon;
}

class PlantStage extends StatefulWidget {
  const PlantStage({super.key, required this.view, this.onView, this.onDetails});
  final StageView view;
  final ValueChanged<StageView>? onView;
  final void Function(AxNode node)? onDetails;

  @override
  State<PlantStage> createState() => PlantStageState();
}

class PlantStageState extends State<PlantStage> {
  final _map = MapController();
  final _solid = GlobalKey<Plant3dViewState>();
  AxViewport? _viewport;

  GeoAnchor? get _anchor => context.read<PlantController>().details?.card.anchor;

  void focus(String id) {
    final p = context.read<PlantController>();
    final n = p.node(id);
    if (n == null) return;
    p.ax.select([id]);
    final a = _anchor;
    if (widget.view == StageView.solid) {
      _solid.currentState?.focus(id);
    } else if (widget.view == StageView.map && a != null) {
      _map.move(a.toLatLng(n.position), _map.camera.zoom < 19 ? 19.5 : _map.camera.zoom);
    } else {
      p.ax.focusOn(id);
    }
  }

  void _camera(MapCamera c) {
    final v = _anchor?.viewport(c);
    if (v != _viewport) setState(() => _viewport = v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.read<PlantController>();
    final details = context.select<PlantController, PlantDetails?>((c) => c.details);
    final editing = context.select<PlantController, bool>((c) => c.editing);
    final boundaryMode = editing && p.ax.mode == AxMode.boundary;
    final anchor = details?.card.anchor;
    final solid = widget.view == StageView.solid && !editing;
    final onMap = widget.view == StageView.map && anchor != null;
    final doc = details?.document ?? const AxDocument();
    final empty = !editing && doc.nodes.isEmpty;

    final AxDiagram diagram;
    if (onMap) {
      diagram = AxDiagram(controller: p.ax, transparent: true, externalViewport: _viewport ?? const AxViewport(), showGrid: false, fitOnFirstLayout: false, onDoubleTapNode: widget.onDetails);
    } else {
      diagram = AxDiagram(controller: p.ax, onDoubleTapNode: widget.onDetails, onTapEmpty: (_) {});
    }

    return Stack(
      children: [
        Positioned.fill(
          child: solid
              ? _Solid(stage: _solid, plant: p, onDetails: widget.onDetails, onView: widget.onView)
              : onMap
              ? _MapDrop(
                  viewport: _viewport,
                  onDrop: (n, at) {
                    final placed = AxNode(id: p.ax.newId(), kind: n.kind, position: Offset((at.dx / 20).round() * 20, (at.dy / 20).round() * 20), turns: n.turns, size: n.size, tag: n.tag, title: n.title, props: n.props);
                    p.ax
                      ..addNode(placed)
                      ..select([placed.id]);
                  },
                  child: Stack(
                    children: [
                      BaseMap(
                        controller: _map,
                        controls: false,
                        bounds: _bounds(anchor, doc),
                        boundsPadding: const EdgeInsets.fromLTRB(90, 90, 90, 80),
                        onReady: () => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _camera(_map.camera) : null),
                        onMoved: _camera,
                        onTap: (_) => p.ax.clearSelection(),
                      ),
                      if (_viewport != null) Positioned.fill(child: diagram),
                    ],
                  ),
                )
              : diagram,
        ),
        if (empty)
          Positioned.fill(
            child: ColoredBox(
              color: onMap ? Vc.canvas.withValues(alpha: .7) : Colors.transparent,
              child: VcEmpty(
                title: 'Plan boşdur',
                text: p.role.canOperate ? 'Klapan, nasos, çən və ötürücüləri yerləşdirin, borularla birləşdirin.' : 'Operator avadanlıqları yerləşdirəndə burada görünəcək.',
                action: p.role.canOperate ? VcButton.primary('Planı qurmağa başla', icon: VcIcons.edit, onPressed: p.startEditing) : null,
              ),
            ),
          ),
        if (widget.view == StageView.map && anchor == null)
          const Positioned.fill(
            child: ColoredBox(color: Vc.canvas, child: VcEmpty(title: 'Bu zavodun xəritədə yeri göstərilməyib', text: 'Zavodun məlumatlarında yerini seçin. O vaxta qədər qara plandan istifadə edin.')),
          ),
        Positioned(
          right: 16,
          top: 16,
          child: VcZoomButtons(
            onIn: () => solid ? _solid.currentState?.zoomBy(1.35) : onMap ? _map.move(_map.camera.center, _map.camera.zoom + .7) : p.ax.zoomBy(1.35),
            onOut: () => solid ? _solid.currentState?.zoomBy(1 / 1.35) : onMap ? _map.move(_map.camera.center, _map.camera.zoom - .7) : p.ax.zoomBy(1 / 1.35),
            onFit: () => solid ? _solid.currentState?.fit() : onMap ? _map.fitCamera(CameraFit.bounds(bounds: _bounds(anchor, p.ax.document)!, padding: const EdgeInsets.fromLTRB(90, 90, 90, 80), maxZoom: 21)) : p.ax.fit(),
          ),
        ),
        if (boundaryMode)
          const Positioned(
            left: 0,
            right: 0,
            top: 16,
            child: Center(child: _Hint('Ərazi künclərini klikləyin, Enter ilə bağlayın. Esc imtina edir.')),
          ),
        if (!onMap && !solid && !empty && doc.nodes.length > 8)
          Positioned(
            right: 16,
            bottom: 16,
            child: _WhenZoomed(controller: p.ax, child: Container(
              decoration: BoxDecoration(color: Vc.surface1, borderRadius: Vc.radius, border: Border.all(color: Vc.hairline)),
              clipBehavior: Clip.antiAlias,
              child: AxMinimap(controller: p.ax, size: const Size(184, 112)),
            )),
          ),
      ],
    );
  }

  static LatLngBounds? _bounds(GeoAnchor a, AxDocument d) {
    final r = d.contentBounds;
    if (r.isEmpty) return LatLngBounds(a.toLatLng(const Offset(-400, -300)), a.toLatLng(const Offset(400, 300)));
    return LatLngBounds(a.toLatLng(r.topLeft), a.toLatLng(r.bottomRight));
  }
}

/// 3D görünüş. Kompüter onu çəkə bilmirsə, səbəbi yazılır və sxem təklif olunur.
class _Solid extends StatelessWidget {
  const _Solid({required this.stage, required this.plant, this.onDetails, this.onView});
  final GlobalKey<Plant3dViewState> stage;
  final PlantController plant;
  final void Function(AxNode node)? onDetails;
  final ValueChanged<StageView>? onView;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Plant3dEngine.instance,
        builder: (context, _) {
          final engine = Plant3dEngine.instance;
          if (engine.status == Plant3dStatus.unavailable) {
            return VcEmpty(
              title: '3D görünüş açılmadı',
              text: '${engine.reason ?? ''} Sxem və xəritə tam işləyir, idarəetmə dəyişmir.',
              action: Row(children: [
                VcButton.primary('Sxemi aç', icon: VcIcons.plan, onPressed: () => onView?.call(StageView.plan)),
                const SizedBox(width: 8),
                VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: engine.start),
              ]),
            );
          }
          return Plant3dView(
            key: stage,
            controller: plant.ax,
            onOpen: onDetails,
            insets: const EdgeInsets.fromLTRB(16, 64, 64, 16),
            placeholder: Center(child: Text('Zavod 3D-də qurulur…', style: VcType.small.on(Vc.text3))),
          );
        },
      );
}

/// Plan bütövlükdə görünürsə, icmal artıqdır və planı örtür.
class _WhenZoomed extends StatelessWidget {
  const _WhenZoomed({required this.controller, required this.child});
  final AxController controller;
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        child: child,
        builder: (context, child) {
          final v = controller.viewport, b = controller.document.contentBounds;
          final screen = Rect.fromPoints(b.topLeft * v.scale + v.offset, b.bottomRight * v.scale + v.offset).deflate(4);
          final all = (Offset.zero & controller.viewSize).contains(screen.topLeft) && (Offset.zero & controller.viewSize).contains(screen.bottomRight);
          return AnimatedSwitcher(duration: Vc.panel, child: all ? const SizedBox() : child);
        },
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Vc.surface3, borderRadius: Vc.radiusPanel, border: Border.all(color: const Color(0xFF465457))),
        child: Text(text, style: VcType.small.on(Vc.text)),
      );
}

/// Xəritədə boş yerə də avadanlıq atmaq olsun: diaqram orada siçanı xəritəyə buraxır.
class _MapDrop extends StatelessWidget {
  const _MapDrop({required this.child, required this.onDrop, required this.viewport});
  final Widget child;
  final AxViewport? viewport;
  final void Function(AxNode node, Offset plan) onDrop;

  @override
  Widget build(BuildContext context) => DragTarget<AxNode>(
        onAcceptWithDetails: (d) {
          final v = viewport;
          if (v == null) return;
          final at = (context.findRenderObject()! as RenderBox).globalToLocal(d.offset);
          onDrop(d.data, v.toPlan(at));
        },
        builder: (_, _, _) => child,
      );
}
