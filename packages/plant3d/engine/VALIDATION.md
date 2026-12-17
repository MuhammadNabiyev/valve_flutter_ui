# Validation

Measured on 17 December 2026 with the supplied Chromium, real Intel UHD D3D11,
1180 x 800 CSS pixels, host DPR 1.25. Both the Blender Python module (5.3.1)
and a Playwright screenshot passed the initial tooling checks.

`shots/benchmark.json` contains the latest complete run. Automatic quality
selected low, with actual render DPR 0.75. HTML labels retain display resolution.
The render times below measure JavaScript/render submission, not GPU execution;
orbit FPS and frame intervals measure delivered animation cadence.

| Layout | Orbit FPS | Render median / p95 | Frame interval median / p95 |
| --- | ---: | ---: | ---: |
| Demo, 41 devices | 52.7 | see `shots/benchmark.json` | |
| 160 devices | 34.7 | see `shots/benchmark.json` | |

While the camera moves the scene renders at DPR 1, and at 0.75 once a machine has
shown it cannot keep up. At rest it returns to the native DPR with a 30 Hz ceiling.

Cold full-demo ready: 1552.5 ms. Idle: zero new frames over 1200 ms;
paused: zero over 300 ms. Measurements meet the brief's thresholds on this
machine. `demo-auto.png` and `large-auto.png` show that measured tier. The
16 requested presentation captures use high quality and are not evidence of
high-quality performance at the same FPS.

`shots/verification.json`: twelve passing checks, no browser/shader errors.
Checks cover live feedback, tank level, null clearing, same-layout camera
retention, pointer selection/open/hover, keyboard controls, touch orbit and
two-finger dolly/pan, malformed/unknown data, empty designs, pause, and WebGL
loss/recovery. Cold startup also exercises queued native message delivery.

Seven documented visual fix rounds are in `ART-DIRECTION.md`. The independent
finish review accepted the corrected filter AO, refractive water, welded
junction bodies and measured performance, while explicitly limiting its verdict
to those findings.

Remaining concerns: automatic low quality visibly softens thin geometry; some
metal highlights still look more uniform than a product photograph. Generated
bridges handle local pipe crossings, not arbitrary equipment collision or a
full routing solution. Native Flutter/WebView integration was not exercised;
the other engineer owns `lib/`, which was left untouched. Water is a rendered
surface, not a fluid simulation. These limits are also recorded in `NOTES.md`.

The self-contained asset folder is 10.22 MiB (14 files), within the enforced
14,000,000-byte budget. No dependency installation, CDN or runtime internet is
required. The HDR is shipped as a prefiltered half-float reflection mip chain.
