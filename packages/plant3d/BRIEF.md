# plant3d: a real-time 3D plant for ValveControl

You are the 3D art director and graphics engineer. The product is ValveControl: a Windows desktop application in which
factory operators see and drive real valves and pumps through a PLC. The owner looked at our flat 2D symbols and said:
"this is a cartoon, it is funny. I want something magnificent, best practice, 3D." This is that replacement, and it is
the first thing every customer will see. The bar is a commercial **digital twin** (Siemens / AVEVA / NVIDIA Omniverse
industrial demos, high-end product visualisation), not a low-poly game and not a three.js tutorial.

Work only inside `packages/plant3d/engine`, `packages/plant3d/models`, `packages/plant3d/assets` and
`packages/plant3d/fixtures`. Do not touch `packages/plant3d/lib` or anything else in the repository. Never commit.

## What is prepared for you

- `engine/node_modules`: three 0.187, esbuild, playwright-core. Nothing else may be installed; no CDN, no network at
  run time: the plant's network has no internet.
- `engine/vendor`: CC0 HDRIs (`machine_shop_02`, `empty_warehouse_01`, `studio_small_08`) and CC0 concrete PBR sets.
- Blender as a Python module, 5.3.1, headless:
  `C:/Users/AzComp/AppData/Local/Temp/claude/s/502378137623/scratchpad/bl/Scripts/python.exe your_script.py`
  with `import bpy`. **Use it to model the equipment**: real bevels, booleans, lathes, weighted normals, baked AO, GLB
  export. Primitives stacked in three.js are exactly the "cartoon" we are leaving.
- Chromium for screenshots: `C:/Users/AzComp/AppData/Local/ms-playwright/chromium-1243` (playwright-core finds it by
  default). Use the real GPU, for example `--use-angle=d3d11 --enable-gpu --ignore-gpu-blocklist`.
- `fixtures/demo.json` (20 valves, 5 pumps, 3 tanks, 3 filters, 6 sensors, 4 zones, resolved pipe paths),
  `live_running.json` (open, closed, opening, fault, local, offline, interlocked all present), `live_idle.json`.
- Fonts `../axin/assets/fonts/Archivo.ttf` (variable, wdth 62-125, wght 100-900) and `JetBrainsMono.ttf`; copy them.
- `../../DESIGN.md`: the product's design system. Its colours and state vocabulary are binding.

## Deliverables

1. `models/build_models.py`: deterministic, regenerates every model with the Blender module above. Parts that move are
   separate named nodes with a correct pivot.
2. `assets/`: the built engine, self-contained: `index.html`, `plant3d.js` (esbuild, minified), `models.glb`, the
   textures, HDRI and fonts actually used. Whole folder under 14 MB. Relative URLs only. It is served by the host from a
   virtual https origin; `fetch` works, `file://` does not need to.
3. `engine/src/*.js`: readable modules, `engine/build.mjs`, `engine/tools/shot.mjs` (a small static server plus
   Playwright screenshots of the states below), `engine/tools/bench.mjs` (frame times).
4. `NOTES.md` in `packages/plant3d`: how to rebuild, how to add a device kind. One page.

## World

Plan coordinates are pixels of the drawing: `x` right, `y` down. Map them to the floor: 40 plan units = 1 world unit,
plan x to world X, plan y to world Z. A valve's ports are 80 plan units apart. Whatever the customer draws in the editor
must come out as a good-looking plant without hand-placement, including ugly layouts, other rotations (`turns` is
quarter turns clockwise), all kinds and all valve styles. Pipe centreline height: one constant for the process lines.

- **Ground**: one cast slab in the shape of `boundary` (a polygon, sometimes absent: then a rounded rectangle around the
  equipment), a believable edge, dark sealed concrete with soft broken reflections, expansion joints. Around it darkness
  fading into the page colour `#0E1213`. No grid-paper floor, no skybox visible.
- **Zones**: painted floor boundary in worn line paint plus the zone title stencilled on the concrete near its corner,
  readable from the default camera. Free `label` nodes are stencilled text too.
- **Pipes**: stainless or painted steel per medium, correct diameters from `width`, long-radius elbows with weld seams,
  flanged joints at every device port, reducers where width changes, welded tees at junctions, pipe supports at sensible
  distances standing on the floor. Two process pipes that cross: one rises over the other with elbows. Medium is shown
  the way a real plant does it: a coloured identification band with a flow-direction arrow at intervals, in the DESIGN
  media colours, muted. Where there is flow (`flows[edgeId] > 0`), and only there, show it moving: choose something
  physical and elegant (for example light travelling inside a glazed slot along the top of the pipe). It must read at a
  glance from the default camera, and be absent when there is no flow.
- **Edges from a sensor's port `p`** are instrument impulse lines: 8-10 mm tube with clips, not process pipe.
- **Valves** with an electric multi-turn actuator (this is what the plant really has): flanged body, bonnet with studs
  and nuts, yoke, stem, actuator gearbox with cooling ribs and a handwheel, cable glands with cable drops, a glazed
  local position indicator, and a **status light ring** readable from the default camera. Four body styles, clearly
  different silhouettes: `gate` (rising stem, tall bonnet), `globe` (bulged round body), `butterfly` (thin wafer body
  between flanges, quarter-turn gearbox), `ball` (compact body, cylindrical ends, quarter-turn actuator with a large
  position beacon). Moving parts follow `position` 0..1 exactly and linearly: rising stem, indicator, beacon. The
  handwheel spins while it is moving.
- **Pumps**: close-coupled or frame-mounted centrifugal pump on a grouted baseplate: finned motor with terminal box and
  fan cowl, coupling guard, volute with suction and discharge flanges. `in` and `out` are at x -1 and +1 world units at
  the pipe height, so resolve the discharge nozzle into the line with a believable bend. Coupling or shaft visibly turns
  with `speed`. `drive: vfd` gets a small wall/pedestal drive cabinet beside it, `direct` gets a starter box.
- **Tanks**: the plan rectangle `w` x `h` is the footprint and the ports sit on its edges (offsets: `l`,`r`,`t`,`b` at the
  middle of the sides; `lt`,`lb`,`rt`,`rb` on the left/right sides, 40 plan units from the top/bottom corners). Water:
  an open-top stainless vessel with rounded corners, stiffening ribs, rim, ladder and a walkway rail where it fits, with
  **real water inside whose surface height follows the level**, and a tall sight-glass on the camera side with
  graduation. Chemical and oil: a closed vessel with manhole and the same sight-glass. The medium of a tank is the medium
  of its connected edges. Level comes from `live[props.sensorId].value` (0..1). Unknown level: no water surface shown and
  the glass reads empty-unknown, never zero.
- **Filters**: vertical dished-end pressure vessels on legs, inline nozzles, manway, pressure gauges. **Exchanger**:
  shell and tube on saddles. **Terminals**: the line passes through a flanged wall/kerb sleeve at the edge with its name
  stencilled beside it. **Sensors**: a transmitter on a pipe stand, display housing with the live value on its small LCD,
  letters (`LT`, `PT`, `FT`) on the nameplate.
- Equipment proportions must feel right next to each other; add restrained scale cues (a cable tray run, drain
  channel) only where they are generated safely from the layout. No people, no clutter, no logos, no real brand names.

## Light and material

Physically based, filmic (AgX or ACES, judge by eye), warm key from a high softbox with soft contact shadows, cool fill,
HDRI only as reflection. Ground-truth ambient occlusion or baked AO so things sit on the floor. Machined stainless with
anisotropy-like streaks, cast bodies with fine-grain normal, powder-coated actuators in a deep muted petrol, satin black
handwheels, brass only for selection. Edges must catch light: that is what separates this from a cartoon. Restrained
bloom only on lamps. Exposure such that text2-grey equipment is clearly visible on an ordinary office monitor: moody, but
never murky. Antialiased: no crawling edges on thin tubes.

State colours are reserved (DESIGN.md table): the status ring and the label icon are the only places that use them.
Equipment itself never changes body colour. Offline: ring off, device slightly desaturated. Fault: ring red, slow pulse.

## Labels

Crisp HTML overlay, Archivo, engraved-nameplate look from DESIGN.md: tag (width 112, weight 600) and one value line
(`100%`, `İşləyir 70%`, sensor `valueText`), with the state's own icon shape as inline SVG (shapes in DESIGN.md) since
colour alone is never enough. Azerbaijani state words: see DESIGN.md, plus `Naməlum`, `—`. A thin leader to the device.
Collision handling by priority (selected, fault, moving, then the rest) with a short hysteresis so labels never flicker.
Zoomed out: icon and tag only; further out: icon only, except priority ones. Constant screen size, honours `textScale`.

## Camera and interaction

Perspective, long lens (about 28-32 degrees), default three-quarter view from the plan's bottom edge that frames the whole
plant within `insets`. Damped orbit (right or left drag on empty space), pan (middle drag, shift-drag, space-drag), wheel
zoom to the cursor; polar angle never below the floor and never upside down; limits so the plant cannot be lost. Touch
works. Arrow keys pan, `+`/`-` zoom, `0` fit. Click selects (a drag is not a click), double-click sends `open`, click on
empty floor clears. Hover: soft highlight and pointer cursor. Selection: brass outline plus a thin brass ring on the
floor. Camera flights 450 ms, eased, interruptible. `reducedMotion`: no flights, no pulses, flow shown as static arrows.

## Host protocol

Messages are plain objects. In: `window.chrome.webview` `message` events (`event.data`), and `window.plant3d.send(obj)`
for tests. Out: `window.chrome.webview.postMessage(obj)` when present, always also `window.plant3d.onmessage?.(obj)`.

In:
- `{type:'init', textScale, reducedMotion, quality:'auto'|'high'|'medium'|'low', lang:'az'}`
- `{type:'design', nodes, edges, boundary}` full replacement; keep the camera if the plant is the same size and place.
- `{type:'live', devices:{id: live}, flows:{edgeId:0..1}}` merges, arrives up to 10 times a second; interpolate
  positions between updates, no stepping. `live: null` clears everything to unknown (neutral, no state claims).
- `{type:'select', id|null, focus:bool}`, `{type:'view', preset:'iso'|'top'|'front'}`, `{type:'zoom', by}`,
  `{type:'fit'}`, `{type:'insets', left, top, right, bottom}` css px covered by host panels,
  `{type:'pause', on}` stops rendering completely.

Out: `{type:'ready', version, gpu}` after the first complete frame, `{type:'select', id|null}`, `{type:'open', id}`,
`{type:'hover', id|null}`, `{type:'view', custom:bool}` when the camera leaves or returns to the fitted view,
`{type:'stats', fps, quality}` at most once a second while rendering, `{type:'error', message}` for anything fatal, and
`{type:'lost'}` / `ready` again around a WebGL context loss, which must recover.

Unknown kinds, broken paths, duplicate tags, an empty design, 64 valves + 32 pumps + 64 sensors: never throw, never NaN.

## Performance

The control-room PC has integrated graphics. On this machine's Intel UHD, 1180 x 800 css px at DPR 1.25: 50+ fps while
orbiting the demo plant, 30+ with 160 devices; an idle scene with nothing moving renders zero frames. Instancing and
merged static geometry, shadow map re-rendered only when something that casts moves, `auto` quality steps down (DPR, AO,
shadow size) from measured frame time and never oscillates. First complete frame under 2.5 s.

## How to work

Look at your own renders: view the PNGs, criticise them as a hostile art director, and iterate. Do at least five full
look-and-fix rounds. Start with one gate valve and its pipe, close up, until it looks like a product photograph; then the
other kinds; then the composed plant. Screenshots to leave in `engine/shots/`: `hero` (running, default view 1440x900),
`idle`, `top`, `focus-gate`, `focus-globe`, `focus-ball`, `focus-butterfly`, `focus-pump`, `focus-tank`, `focus-filter`,
`focus-sensor`, `fault`, `unknown` (no live), `ugly` (a nasty random layout with rotations, all kinds, crossings),
`large` (160 devices), `small` (760x480).

Finish only when the engine is wired end to end and every shot is something you would put on the product's front page.
Report: what you built, what you are still unhappy with, measured frame times, files. Be honest about anything unverified.
