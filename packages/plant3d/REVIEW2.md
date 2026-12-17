# Review of round one, and what round two must reach

The base is strong: modelled valves, seams, studs and labels are far beyond the old symbols. Close-ups of the globe and
ball valve are nearly there. The composed plant is not front-page material yet. Fix all of this, in this order, and keep
looking at your own renders with a hostile eye.

## A. Composition and light (the owner sees `hero` first)

1. The plant fills 60% of the frame and the camera is too diagonal. Frame by the projected equipment points, not a
   sphere: the plant must fill about 92% of the free width or height inside `insets`. Yaw about 14-20 degrees, pitch
   about 40-45 degrees for wide plants; choose the side so that tall tanks do not hide the line behind them.
2. Light is uneven for no reason: the left is washed out, the right is black. Key light over the plant centre with a
   gentle falloff toward the slab edge on all sides, defined soft shadows, strong contact shadow under every device.
3. Everything is the same pale grey, so it still reads as plaster. Give materials real contrast: cast valve bodies and
   pump volutes in epoxy-coated deep anthracite-blue (about RAL 5011/7016, visibly darker than the pipes), pipes in
   brushed stainless with darker reflections and long streaks, flanges machined and brighter, zinc-yellowish studs,
   actuators and motors petrol as now, handwheels satin black. Lower the white point: no large surface near white.
4. The slab looks like a floating tile. Put it in a dark hall: a large floor continuing beyond the slab and fading into
   `#0E1213`, slab raised a little with a chamfered, lit edge. Remove the brown tint in `top`.
5. Zones must read: a slightly different sealed floor tone inside each zone plus the painted line, and the zone title
   stencilled much larger (legible in `hero`), never under equipment, always upright for the default camera.

## B. Equipment

6. **Pumps**: the pipe arching over the motor like a kettle handle is wrong. Replace with a **vertical in-line pump**:
   suction and discharge flanges opposite each other on the pipe axis, ribbed volute between them on a foot and grouted
   plinth, open lantern with guard and the visibly turning coupling, tall finned vertical motor with terminal box and
   fan cowl on top, status light ring around the motor's top. Clearly bigger than a valve, instantly a pump.
7. **Tanks** look like white plastic boxes. Corner radius at most 30 plan units, so the side ports 40 units from the
   corner meet a flat wall (now the nozzle plates sit at odd angles on the curve with a loose pipe end). Brushed
   stainless panels with vertical seams, horizontal stiffeners with gussets, rolled rim, darker wet interior wall above
   the water, proper welded nozzles with pads. Water: deep blue-green that darkens with depth, gentle animated normal,
   sky-like softbox reflection, a thin meniscus line; not a flat turquoise sheet. Sight-glass at least 2.5 times wider
   and lit from behind, level readable in `hero`. Lower the vessel a little so it does not hide what is behind.
8. **Cables** end in mid air above the floor. Run them down the stand into a small conduit stub or floor box.
9. **Terminals**: the tombstone is odd. Let the line turn down with an elbow into a flanged floor sleeve with a grating
   frame, name stencilled beside it, arrow showing in or out.
10. **Flow** is invisible in `hero`. It must be the thing that makes the plant feel alive: a glazed slot along the top of
    the pipe with bright travelling pulses in the medium colour, soft bloom, speed following flow, visible from the
    default camera; the slot dark where nothing flows. Identification bands smaller and more muted so they do not compete.
11. **Status** must read in `hero` without labels: make the ring a thicker emissive light band around the actuator
    head, visible from all sides, with bloom; off = dark glass. Moving: light running around the ring in the direction
    of travel. Fault: red pulse plus red light cast on the body.
12. The impulse line of a tank transmitter must end at a proper small tapping on the tank, close to it, not across air.

## C. Labels

13. They cover the plant. Target: the equipment is the hero, labels are captions. 11 px tag (12.5 px when selected),
    plate 20 px high, placed above the device's highest point so it never covers the device itself or a neighbour's
    actuator; move or drop by priority. Default zoom of the demo plant: icon + tag, at most 3% of the canvas covered.
14. Tanks, filters, exchangers and terminals have no state of their own: no state icon, never a question mark. A tank
    shows its tag and level (`62%`). A sensor shows tag and `valueText`; no ring icon when normal; warning/fault icon
    only when it is warning/fault/offline.

## D. Engine

15. `auto` falls to DPR 0.75 and everything is blurred on the machine the owner uses. At rest the picture must be at
    native DPR with AO and full antialiasing; if only flow or a rotor is moving, cap at 30 fps at native DPR. While
    orbiting drop to DPR 1.0 at most one step further, then refine within 150 ms of stopping. Request
    `powerPreference: 'high-performance'`. Re-measure in the same way.
16. Protocol as the Flutter host sends it: `{type:'select', id, ids:[...], focus}` (several ids: outline all, ring on
    each, no flight unless `focus`); `{type:'live', live:null, devices:null}` clears everything; `init` may arrive again
    with another `textScale`. After a context loss you restore the last design and live data yourself.
17. Right-button, middle-button and wheel all arrive as ordinary mouse events. Space/keys usually do not arrive at all.

## E. Stills for the rest of the product

The flat drawings in side panels, the simulator and the editor palette are replaced by renders of the same models.
Write `engine/tools/stills.mjs` (Playwright, highest quality, transparent background, soft baked contact shadow in the
alpha, camera three-quarter from front-left slightly above, device centred and filling the frame with 4% margin,
identical camera within a set) producing into `packages/plant3d/stills/`:

- `valve_gate.webp`, `valve_globe.webp`, `valve_butterfly.webp`, `valve_ball.webp`: sheets of 21 frames, position
  0, .05 … 1, 7 columns x 3 rows, 336 x 318 px per frame, with a short stub of flanged pipe on both sides; the lamp dark.
- `valve_*_lamp.webp`: one frame, white on transparent, only the light band as seen from that camera (occluded parts
  removed) so the host can tint it and add its own glow.
- `pump.webp`: 12 frames of the turning coupling (one loop), 4 x 3, 336 x 318 each; `pump_lamp.webp` the same way.
- `icon_<name>.webp`, 192 x 192, one still each: the four valves half open, pump, tank, filter, exchanger, sensor,
  source, sink.
- `login.webp`: 1920 x 1600, about 400 KB: a cinematic, low, long-lens view along a line of the running demo plant, no
  labels, shallow depth of field, composed with the calm dark area on the left third. This is the sign-in background.

Update the sixteen screenshots, the checks, the measurements and NOTES.md. Do not initialise graft here and do not
create `.claude`, `.mcp.json` or `AGENTS.md` files. `packages/plant3d/lib`, `stills/` consumers and everything outside
this folder belong to the other engineer. Report honestly what is still weak.
