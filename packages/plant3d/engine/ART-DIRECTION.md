# Plant3D visual iteration record

The visual authority is ../../DESIGN.md: graphite instrument bench, Archivo
nameplates, brass selection, and state colour only on lamps and label icons.
This is an Operate surface: the plant fills the viewport without another app shell.
The physical scene is a control room display, with high soft warm light, cool
reflection fill, sealed concrete and manufactured metal edges.

The direction is pinned by BRIEF.md. The signature interaction is a flight from
the whole plant into a feedback-driven, individually selectable actuator.
The first viewport frames the generated slab and its entire equipment layout;
host insets displace the camera framing, not the device positions. The visual
review uses real GPU screenshots of the implementation, not generated comps.

1. `shots/round1.png`: isolated gate valve and pipe. Found displaced dynamic
   parts, over-bright concrete and a bounding-box selection. Fixed Blender pivot
   transforms, concrete albedo and silhouette selection.
2. `shots/round2.png`: composed plant. Checked relative scale, floor stencils,
   pipe routing, tank interiors and plate density. Started geometry and GPU
   optimisation after measuring performance, while preserving bevels.
3. `shots/round3.png`: repeated whole-plant check. Fixed analog/tank unknown
   icons for known readings and forwarded connected sensor values to tank plates.
4. `shots/round4.png`: revised gate close-up. Fixed a visible stem gap, reduced
   selection thickness and removed aliased roughness stripes. Added an actual
   machined boolean indicator recess and retained baked AO in the lighter GLB.
5. `shots/round5.png` and the first complete focus matrix: found cropped pump
   focus, a tank-occluded sensor, butterfly spool gaps and glTF-sanitized motion
   names. Fixed bounds-based obstruction-aware focus, spool lengths and node names.
6. Full matrix recapture: lifted the ball beacon above its cover; exposed a
   rotating coupling key; shortened the pump motor and routed discharge around
   it; formed the filter body with a continuous dished lathe profile. Reduced
   impulse tubing to 10 mm and engraved the instrument nameplate in dark ink.
7. Independent review and final recapture: replaced junction spheres with
   Blender-authored welded tee/cross bodies; subdivided the vessel shell for AO
   and applied baked occlusion to indirect light so metal retains its pigment.
   Added water refraction and wave normals. Cached the full prefiltered HDR
   mip chain and prewarmed shaders to meet cold startup. Cleared orbit inertia
   on fitted camera moves so a settled scene schedules zero frames.

The numbered images retain earlier evidence. The unnumbered requested shots
are the final, rebuilt screenshot matrix. Performance and protocol results are
in shots/benchmark.json and shots/verification.json. No native Flutter/WebView
session was used: lib/ belongs to the other engineer.

The independent review accepted those four specific corrections (vessel AO,
water, junctions, performance). It did not certify every view as photographic.
The high-quality matrix and the two `*-auto.png` captures deliberately expose
the difference between presentation quality and the measured integrated tier.
