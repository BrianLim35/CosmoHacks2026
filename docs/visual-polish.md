# Campus visual polish (first pass)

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

Static campus about 44k vertices (48k at full progress), up from 8k; a person about
780 vertices, up from 240. Both are inside the test budgets.

## Known limits

* Buildings can still hide the student when the camera looks over a roof; Q/E turns
  the view.
* Residents are drawn every frame, so eight detailed people cost more than before.
* Frame rate of the release build has not been measured.
