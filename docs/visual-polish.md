# Campus visual polish

Rendering only: the layout of places, paths and doors, movement, collision and
all gameplay are unchanged. Before/after screenshots are in `docs/screenshots/`
(`before-*.png`, `after-*.png`).

## What changed

* **Buildings** (`campus/campus_mesh.lua`): stone plinths and light corner
  quoins; cornices or parapets; windows with frames, sills, a cross bar and
  sky-reflection glass; framed double doors with steps and a posted awning.
  Each place has its own silhouette detail: dormers, chimney and shutters (Dorm);
  columns, pediment, skylight and rooftop unit (Library); front gable with a clock
  and a cupola (Lecture Hall); shopfront glazing and flags (Student Centre); setbacks,
  corner pillars and a lit mast (Career Centre); stools and a vent (Cafe); a banded
  dome with a lantern and a marked pitch (Recreation Centre).
* **Characters** (`campus/figures.lua`): slimmer proportions with a neck, head with
  hair and eyes, two-segment arms and legs whose knees and elbows bend as they swing,
  hands and shoes. Residents now differ in skin, hair and trousers.
* **Landscape**: mottled grass tiles, kerbed paths, a banded plaza, planters ringing
  the plaza (they block movement; `locations.planters`), three kinds of rounded tree
  with soft shadows, softer building shadows, better lamps and Atlas Board, and a
  tree line framing the island.
* **Lighting** (`campus/geometry.lua`): warm sunlit faces and cool, slightly darker
  shade, still baked into vertex colours (no shader change).
* **Camera** (`campus/camera.script`): while a panel is open the camera looks about
  5.5 m to the student's screen-right, so the student stays visible beside the panel.

## Budget

First pass: static campus about 44k vertices, up from 8k; a person about 780, up from 240.
Second pass (batch 4.6): tests allow 110k for the campus and 1500 for a person. A frame
draws about 80k vertices in 48-52 draw calls, up from 55k in 34.

## Second pass (batch 4.6)

Rounded figures with idle movement and props; tiled roofs, shrubs, benches, picture signs
and a compass in the plaza; shadows that follow the sun; windows and lamps that light in the
evening; rounded panels and a drawn timetable. All geometry and textures are made in code.

## Measured (headless Chrome, Intel graphics, one Windows laptop, 1280x720)

| | Before | After |
|---|---|---|
| Standing | 137-139 fps, 4.8-5.4 ms of processor time a frame | 129-132 fps, 5.6-6.2 ms |
| Walking | 96-99 fps, 9.9-10.3 ms | 104-110 fps, 8.9-9.5 ms |
| First drawn frame | about 1.6 s | about 1.6 s |

Walking was 11.7-12.3 ms until the stride was cached (`campus/walk_cache.lua`): each step is
built once per direction and reused.

These are one machine's numbers. Chrome's four-times processor slowdown gave two very
different answers on different runs, for old and new builds alike: about 65-120 fps, or
10-24 fps. A weak laptop may therefore run slowly; nobody has tried one.

## Known limits

* Buildings can still hide the student when the camera looks over a roof; Q/E turns
  the view.
* Residents are drawn every frame, so eight detailed people cost more than before.
