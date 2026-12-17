# Plant3D

The renderer is in `engine/src/`; `assets/` is the self-contained offline host
payload. Equipment comes from Blender, including real bevels, a boolean actuator
recess, turned flanges and pressure shells, face-weighted normals and Cycles AO
baked into vertex colours. Moving stems, handwheels, beacons, local indicators
and pump coupling keys retain separate pivots. `lib/` has not been edited.

From this folder, regenerate the models in PowerShell. Blender runs as a Python module (Python 3.13, `bpy` 5.3.1):

```powershell
py -3.13 -m venv .bpy; .bpy/Scripts/pip install bpy==5.3.1
.bpy/Scripts/python models/build_models.py
node engine/build.mjs
node engine/tools/stills.mjs        # pictures for panels, simulator, palette and sign-in
node engine/tools/shot.mjs
node engine/tools/verify.mjs
node engine/tools/bench.mjs
```

Nothing needs to be installed. The model bake is CPU-only; allow a few minutes.
If the HDRI changes, run `node engine/tools/bake-env.mjs` before the engine build;
the shipped `environment.bin` already contains the full prefiltered HDR mip chain.
`--no-ao` exists for geometry debugging and is not the shipping build. The build
enforces a 14,000,000-byte asset budget. `node engine/tools/preview.mjs` serves
the demo at `http://127.0.0.1:8783/assets/index.html?demo`. Playwright uses the
supplied Chromium executable and D3D11; `PLANT3D_CHROMIUM` can override its path.

The host serves `assets/index.html` from its virtual HTTPS origin and sends the
plain-object protocol from BRIEF.md. The WebView message handler and
`window.plant3d.send()` share one dispatch path. Messages received during startup
are queued. `ready` follows a complete render; output also reaches `onmessage`.
No camera reset occurs on a same-size, same-place design replacement. Unknown
live data clears claims and liquid surfaces. Layout coordinates are divided by
40; every process port is at 1.35 m. Sensor `p` lines are 10 mm impulse tubes.

To add a kind, create a named Blender template in `build_models.py` with X-axis
ports at ±1 m / 1.35 m high. Keep moving parts under named pivot empties; add the
motion mapping in `PlantWorld.update()`. `world.js` clones and batches templates
into instanced meshes, so devices share geometry and materials. Add custom ports
in `geometry.js:port()`, state/value vocabulary in `state.js`, then exercise it
in the deterministic ugly fixture in `tools/shot.mjs`. Unknown kinds already
receive a neutral fallback. Rebuild both models and bundle; regenerate screenshots.

Requested PNGs are in `engine/shots/`. `benchmark.json` records real Intel UHD
D3D11 frame timings at 1180×800 / DPR 1.25, quality and idle-frame counts;
`verification.json` records protocol and interaction checks. Automatic quality
starts at the integrated tier on Intel UHD, then only steps down from measured
frame intervals. Static equipment is
instanced, pipe/rack geometry is merged, and idle/pause schedule no frames.
See `engine/VALIDATION.md` for measured results and their quality settings.

After new stills copy `valve_*`, `pump*` and `icon_*` to `packages/axin/assets/field/` and `login.webp` to
`assets/entry/plant.webp`. The host integration is tested by `node tools/test_env.mjs --3d` in the repository root.

Limitations: High quality water uses refraction, IOR 1.333 and static wave normals;
lower tiers use reflective transparency. There is no fluid simulation.
Crossovers are deterministic local bridges, not a full pipe-routing
or collision solver: overlapping equipment supplied by an editor remains
overlapping. Flow uses glazed top slots rather than transparent whole pipes.
Soft shadow maps and baked AO are used; there is no screen-space AO or bloom
postprocess. See `engine/ART-DIRECTION.md` for the visual fix rounds and
`assets/CREDITS.txt` for asset origins and font licences.
