# axin - process diagram engine (specification)

A pure Flutter package (no third-party dependencies) that replaces JointJS/Rappid for an industrial control product.
It draws plant equipment and pipes, shows live state and flow, and lets an engineer edit the drawing. Two apps use it:
the operator app (`ValveControl`) and the PLC simulator. Read `../../DESIGN.md` first; it is the visual authority.

The API below is a **contract**: other code is being written against it right now. Names, types and defaults must match
exactly. You may add members, never rename or remove. Export everything public from `lib/axin.dart`.

## 1. Model (`ax_model.dart`) - immutable, value equality, `copyWith`, `toJson`/`fromJson`

```dart
enum AxKind { valve, pump, tank, sensor, junction, terminal, filter, exchanger, zone, label }
enum AxValveStyle { gate, ball, butterfly, globe }        // props['style']
enum AxMedium { water, steam, oil, gas, chemical }

class AxPort { final String id; final Offset offset; final AxDir dir; }   // offset from node position, before rotation
enum AxDir { left, right, up, down }

class AxNode {
  final String id;
  final AxKind kind;
  final Offset position;      // the anchor: for inline equipment this is ON the pipe axis; for tank/zone the centre
  final int turns;            // clockwise quarter turns 0..3
  final Size? size;           // tank, zone, label only; null = default
  final String tag;           // 'KV-101'
  final String title;         // 'Buxar girişi'
  final Map<String, Object?> props;  // open map: style, unit, medium, textSize ... unknown keys must round-trip
  List<AxPort> get ports;     // already rotated by `turns`, offsets relative to position
  Rect get bounds;            // symbol bounds in plan units (no labels), rotation applied
}

class AxEdge {
  final String id;
  final String fromId, fromPort, toId, toPort;
  final List<Offset> waypoints;   // empty = auto-route
  final AxMedium medium;          // default water
  final double width;             // default 1.0, multiplier 0.75..2
}

class AxDocument {
  final List<AxNode> nodes; final List<AxEdge> edges;
  final List<Offset> boundary;    // plant area polygon in plan units, may be empty
  const AxDocument({this.nodes = const [], this.edges = const [], this.boundary = const []});
  AxNode? node(String id); Rect get contentBounds;   // includes boundary; Rect.zero when empty
}
```
JSON is stable and human-readable: `{"nodes":[{"id","kind","x","y","turns","w","h","tag","title","props"}],
"edges":[{"id","from":["id","port"],"to":["id","port"],"points":[[x,y]],"medium","width"}],"boundary":[[x,y]]}`.
`fromJson` tolerates missing optional fields and drops edges whose nodes or ports do not exist.

Grid is 20 plan units. Default port offsets: valve, filter `in(-40,0) out(40,0)`; pump `in(-40,0) out(40,0)`;
exchanger `in(-60,0) out(60,0)`; sensor `p(0,40)` (bubble centre is the position, stem goes to the port);
junction `l r t b` all at (0,0) with their directions; terminal `p(20,0)`, props `role: 'source'|'sink'`;
tank default 120x180 with `t b l r` at side centres plus `lt lb rt rb` 40 units in from the top/bottom on the sides;
zone and label have none. Any port may carry several edges.

## 2. Live state (`ax_live.dart`)

```dart
enum AxMotion { none, opening, closing }       // pumps: starting = opening, stopping = closing
class AxLive {
  final bool online;          // false = stale, draw the offline treatment
  final double? position;     // valve 0..1; null = unknown
  final bool openLimit, closedLimit;
  final AxMotion motion;
  final bool running;         // pump
  final double? speed;        // pump 0..1
  final bool fault, local, interlocked, warning;
  final bool pending;         // a command was sent, PLC has not confirmed yet
  final double? target;       // valve 0..1 while moving/pending
  final double? value;        // sensor value or tank level 0..1
  final String? valueText;    // '4.2 bar'
  const AxLive({this.online = true, ...all optional});
}
```

## 3. Flow (`ax_flow.dart`) - pure Dart functions, unit tested

`Map<String, double> AxFlow.solve(AxDocument doc, Map<String, AxLive> live)` returns flow 0..1 per edge id, following
`from -> to`. An edge flows only if it is on a path from a supply (tank, or terminal `source`) to a consumer (tank or
terminal `sink`) where every valve has `online && position > 0.01` and every pump is `online && running`. The magnitude is the smallest opening
on the best such path (widest-path / bottleneck). Junction, filter, exchanger pass. Cycles must not hang. A tank ends
one path and starts another. No supply or no consumer = no flow. Must handle 300 nodes / 400 edges well under 4 ms.

## 4. Controller (`ax_controller.dart`)

```dart
enum AxMode { view, edit, boundary }
class AxViewport { final double scale; final Offset offset; Offset toScreen(Offset plan); Offset toPlan(Offset screen); }  // screen = plan*scale + offset

class AxController extends ChangeNotifier {
  AxController({AxDocument document, AxMode mode = AxMode.view});
  AxDocument get document;            void load(AxDocument doc);   // resets history, selection
  AxMode mode;                        // setter notifies
  Set<String> get selection;          // node and edge ids
  void select(Iterable<String> ids);  void clearSelection();
  // live (repaints only, must not rebuild widgets)
  void setLive(Map<String, AxLive> all);  void patchLive(Map<String, AxLive> changed);  AxLive? liveOf(String id);
  // editing - each call is one undo step
  void addNode(AxNode n); void updateNode(AxNode n); void addEdge(AxEdge e); void updateEdge(AxEdge e);
  void removeSelection(); void duplicateSelection(); void rotateSelection(); void nudgeSelection(Offset delta);
  void setBoundary(List<Offset> polygon);
  bool get canUndo, canRedo;  void undo();  void redo();
  bool get isDirty;  void markSaved();    // dirty compares with the last saved document
  // camera
  AxViewport get viewport;  void setViewport(AxViewport v);
  void fit({EdgeInsets padding = const EdgeInsets.all(64), bool animate = true});
  void zoomBy(double factor, {Offset? focal});  void focusOn(String id, {double? scale});
  String Function()? idFactory;       // default: random 12 char id
}
```

## 5. Widgets

```dart
class AxDiagram extends StatefulWidget {
  const AxDiagram({super.key, required this.controller, this.theme = AxTheme.dark, this.transparent = false,
    this.externalViewport, this.showGrid = true, this.onTapNode, this.onDoubleTapNode, this.onTapEmpty,
    this.onHoverNode, this.fitOnFirstLayout = true, this.reducedMotion, this.showFlow = true});
  // callbacks: void Function(AxNode node)?; onTapEmpty: void Function(Offset plan)?; onHoverNode: void Function(AxNode?)?
}
```
- `externalViewport != null`: the camera is owned by a map underneath. The diagram must not pan/zoom and must be
  hit-testable **only** over nodes and edges so that the map receives every other gesture. `transparent` drops the
  canvas fill and grid, and puts an opaque canvas-coloured silhouette (and label plates) behind equipment.
- View mode: wheel zoom at cursor, trackpad pinch/pan, drag empty space to pan, click selects, double click callback.
- Edit mode: select, shift/ctrl multi-select, marquee with shift-drag on empty space, drag nodes snapping to the grid
  with alignment guides against other nodes, connect by dragging from a port to another port (ports appear on hover and
  while connecting, valid targets highlight, dropping on a pipe inserts a junction and splits that pipe), drag a pipe
  segment sideways to reroute (stores waypoints), middle-drag or space-drag pans. Moving a node keeps its pipes
  orthogonal.
- Keys in edit mode: Delete/Backspace, Ctrl+Z, Ctrl+Y / Ctrl+Shift+Z, Ctrl+D, Ctrl+A, Ctrl+C/V, R, arrows (20 units;
  Shift+arrows 5), Esc.
- Boundary mode: click adds a vertex, drag moves one, click an edge midpoint handle inserts, Delete removes the selected
  vertex, Enter or clicking the first vertex closes; commits through `setBoundary` as one undo step.
- `DragTarget<AxNode>`: dropping an `AxNode` payload places a copy (new id) at the snapped drop point and selects it.
- Draw order: boundary (fill 3%, 1.5px dashed line), zones, pipes, crossings, equipment, labels, selection, guides.

```dart
class AxSymbol extends StatelessWidget {   // one static symbol for palettes, lists, legends; scales to fit `size`
  const AxSymbol({super.key, required this.kind, this.props = const {}, this.live, this.size = 40, this.theme = AxTheme.dark});
}
class AxMinimap extends StatelessWidget { const AxMinimap({super.key, required this.controller, this.size = const Size(180, 120), this.theme = AxTheme.dark}); }

class AxFieldValve extends StatelessWidget {   // large realistic motorised valve for the simulator and the inspector
  const AxFieldValve({super.key, required this.live, this.style = AxValveStyle.gate, this.size = const Size(220, 260),
    this.medium = AxMedium.water, this.flowing = false, this.theme = AxTheme.dark});
}
class AxFieldPump extends StatelessWidget {    // large realistic motor + centrifugal pump
  const AxFieldPump({super.key, required this.live, this.size = const Size(240, 180), this.theme = AxTheme.dark});
}
```
`AxFieldValve` is the signature object of the product: a front elevation of a flanged pipe with a cut-away body so the
closing element is visible (gate wedge slides, ball and butterfly disc rotate, globe plug lifts), a yoke and stem, and an
electric actuator with housing, cable glands, a handwheel and a round position window. While `motion != none` the stem
thread and handwheel visibly turn in the right direction; the closing element is always exactly at `live.position`, with
short linear interpolation between updates (PLC updates arrive every ~200 ms; no spring, no overshoot). Medium fills
the body in proportion to the opening and moves only when `flowing`. Fault, local and interlock appear as drawn badges on
the actuator. Solid, restrained shading: flat facets and one soft light direction. No glow, no reflections, no neon.
`AxFieldPump`: motor with cooling fins, coupling, volute with a visible turning impeller.

## 6. Drawing

- Follow DESIGN.md tokens; put them in `AxTheme` (`const AxTheme.dark`), every colour overridable with `copyWith`.
- Valve symbol at 72-80 units: opposed P&ID triangles on the pipe axis with flange ticks, stem, rectangular actuator
  above carrying a clear M. The triangles **fill with state colour in proportion to position** (closed = solid neutral,
  open = state-open outline with light fill) so 20 valves can be read at a glance. Position text `75%` near the tag, `—`
  when unknown. Chevrons for travel, a target tick while moving/pending, badges for fault / local / interlock placed so
  the silhouette survives. The four styles differ in the body as P&ID does (ball: circle, butterfly: disc, globe: dot).
- Pump: circle with discharge triangle, impeller turning while running. Tank: vessel with dished ends, level fill with a
  quiet surface line, level text. Sensor: ISA bubble with function letters from props `letters` ('PT','FT','LT','TT'),
  value text on a plate. Terminal: flow arrow with the title. Zone: dashed area with its title at the top left.
- Labels (tag in Archivo wdth 112 / wght 600, title, value) stay upright at any rotation, sit clear of the pipe, and keep
  readable size: below scale 0.55 hide titles, below 0.35 hide values, below 0.22 hide tags.
- Pipes: 7 casing + 3.5 core. Moving 12-unit segments every 44 units, gradient between the medium's two stops, speed
  10..34 units/s by flow magnitude, phase continuous through bends, direction `from -> to`. No flow: empty pipe colour.
  Rounded bends radius 8. Unconnected crossings draw a small bridge on the horizontal pipe. Orthogonal auto-router
  avoids passing through equipment bounds when a reasonable route exists.
- Text uses package fonts: `fontFamily: 'Archivo', package: 'axin'` with `fontVariations` for wght/wdth and
  `FontFeature.tabularFigures()`.

## 7. Performance

100 nodes / 120 pipes at 60 fps on an office PC. Separate repaint boundaries: static equipment+pipes (cached picture,
redrawn only on document/live/theme change), flow layer (ticker), interaction overlay. The ticker runs only while
something actually animates. Live patches never rebuild widgets. Never allocate in the per-frame flow path what can be
precomputed (cache path metrics per edge).

## 8. Quality

- `flutter analyze` clean; unit tests for model JSON round-trip, flow solver (series, parallel, closed valve, cycle,
  two tanks, offline valve), router (orthogonal, ends at ports), undo/redo, dirty flag, viewport math; widget tests for
  select, drag-snap, connect, delete, drop from palette, external viewport pass-through.
- `test/gallery_test.dart` renders PNGs into `test/out/` (git-ignored) with the real fonts loaded through `FontLoader`:
  a demo plant (2 tanks, 2 pumps, 6 valves in mixed states, sensors, junctions), every symbol in every state, and
  `AxFieldValve` at 0, 35, 100%, opening, fault, local. Look at these images yourself and refine until they are good.
- Semantics: each node exposes `tag, title, state in Azerbaijani`.
- Azerbaijani state words: Açıq, Bağlı, Açılır, Bağlanır, İşləyir, Dayanıb, Nasazlıq, Yerli idarə, Kilidlənib,
  Əlaqə yoxdur. Code and comments in English.
