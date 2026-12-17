# axin

ValveControl's Flutter process diagram library. Runtime and development dependencies come only from the Flutter SDK. Import `package:axin/axin.dart` for the complete specified API.

```dart
final controller = AxController(document: document, mode: AxMode.edit);
controller.setLive({'KV-101': const AxLive(position: .75)});

AxDiagram(controller: controller);
AxMinimap(controller: controller);
AxFieldValve(live: const AxLive(position: .35));
```

Dispose controllers when their owning screen closes. `load` resets history and saved state. Live patches use a separate repaint notification; they do not create history entries or rebuild diagram widgets. Drag previews commit as one undo entry. Copy/paste is local to the controller.

The model uses plan coordinates and clockwise quarter turns. JSON preserves arbitrary JSON-compatible properties and drops broken connections. `AxRouter.route` returns orthogonal points at actual ports; manual waypoints remain orthogonal after equipment moves. The flow solver caches document topology and computes directed bottlenecks independently of rendering.

View mode supports cursor-centred wheel zoom, trackpad gestures and empty-space panning. Edit mode adds port dragging, junction insertion, segment dragging, snapping, alignment guides, additive selection, shift-marquee, keyboard editing and palette drops. Middle button or Space pans. Boundary mode holds a draft until Enter or a click on the first vertex commits it. Escape discards the draft.

For a map overlay, supply `externalViewport` and `transparent: true`. Empty-space hit tests pass to the map. Equipment silhouettes and label plates protect contrast. The diagram never changes an external camera.

The renderer caches equipment and pipe pictures separately from labels, precomputes pipe metrics and gradient dash paths, and isolates the flow and interaction layers with repaint boundaries. A ticker runs only when visible flow or equipment motion needs it. Reduced motion uses static flow arrows. Field feedback interpolates linearly over 180 ms; alarms and pending marks update immediately.

Run from this directory:

```sh
flutter pub get --offline
flutter analyze
flutter test
```

The gallery test loads bundled Archivo through `FontLoader` and writes ignored PNGs to `test/out/`: `plant.png`, `symbols.png`, `field.png`, and `overlay.png`. The gallery covers the demo plant, every equipment kind and valve style across eleven states, field cutaways, rotation, crossings and map contrast.

Two visual refinement passes strengthened closed/open aperture contrast, added Azerbaijani state words, corrected palette proportions and label previews, clarified cutaway seats and facets, and kept labels readable while zooming. Automated tests cover model, solver, routing, history, camera math, editing gestures, map pass-through, accessibility and feedback interpolation. Sustained 60 fps still needs profiling on the target office PC; widget tests do not establish GPU performance.
