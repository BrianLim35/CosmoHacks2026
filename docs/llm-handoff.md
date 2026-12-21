# The Opportunity Atlas — handoff for the next developer or LLM

> **Historical snapshot:** This handoff describes the December 21 prototype at `9bb891e`. The current `main` branch also contains the later campus, planner, story, camera, and test work merged in `246d43d`. For new changes, read `docs/progression.md`, `docs/story-mode.md`, `docs/visual-polish.md`, and the current source before relying on the older architecture below.

**Snapshot:** December 21, 2026 (Singapore time)  
**Repository:** `/Users/brianlim/Desktop/CosmoHacks2026`  
**Gameplay baseline before this handoff:** `9bb891e` (`Polish local atlas and simplify final plan`)  
**Engine:** Defold 1.14.2; project entry point `game.project`

Read this document with the current source files. It describes the implemented app, the intended idea, user preferences, and remaining work. If the code and this document differ, inspect the code and ask before changing the product direction.

## 1. Product idea and intended experience

**The Opportunity Atlas is a playable semester planner.** It helps a student rehearse the question: **“What should I take on this semester, and what will I have to give up?”** The player explores a stylized campus map representing the next few months. Places represent opportunities such as study time, a coding club, paid work, community service, a career conversation, and protected downtime. Time and effort are constrained; choices can open other paths or make them harder to fit.

The goal is a game about changing paths, not a questionnaire with a decorative score. A route can open when its prerequisite is chosen. Weekly commitments continue into later chapters. One-time actions use time in only the chapter when chosen. When a surprise reduces available time, the player must revisit a plan that may no longer fit. The ending explains what was selected, what remains unallocated, which priorities received an action, and which tradeoffs remain.

The game is a **scenario rehearsal**, not a prediction, academic recommendation, or complete calendar. It should never suggest that its fictional hour estimates are measured student averages. A user may use a fictional profile. Do not require private personal data to play.

The initial concept specified one profile, one semester, about 12 meaningful choices, three chapter events, and a final plan suitable for a two-to-three-minute demo. The implemented prototype follows that scope. The visual reference was [Singapore 2050 — Climate Resilience Quest](https://devpost.com/software/singapore-2050-climate-resilience-quest): a compact story world, limited resources, visible consequences, and a final review. No assets or code from that project were copied.

## 2. Current player flow

1. **Welcome:** An introductory campus scene states that the player is rehearsing a semester. Mouse or Up/Down plus Enter can navigate. M toggles sound.
2. **Priorities and capacity:** Choose exactly two of Academic progress, Belonging, Career exploration, and Wellbeing. Set 0–40 estimated *flexible hours per week* with one-hour or five-hour controls. Those hours are meant to remain **after** classes, required study, sleep, meals, travel, care, and already committed work. Choose low, medium, or high effort tolerance. The default 20 hours is only an example.
3. **Early semester:** Explore the map and inspect opportunities. Each card explains its purpose, possible benefit, uncertainty, weekly or one-time status, estimated hours, and rough effort. The player can adjust a card's hour estimate and take or release it. A choice that would exceed the current time cap is rejected. The map changes color and opens prerequisite routes when relevant.
4. **Midterms and late semester:** Advancing adds one automatically drawn extra event in each of these chapters. The player does not choose the event. It deducts 1–4 hours according to its event type, from the **hours available entering that chapter**, so the second deduction builds on the first. Availability stops at zero. The event overlay explains the original estimate, entering hours, event cost, new available hours, and planned hours. If a recurring plan is now overloaded, the player revises it before finishing.
5. **Check Week:** A seven-day grid has three three-hour windows per day: `09-12` = 9 AM–noon, `13-16` = 1–4 PM, `18-21` = 6–9 PM. The player marks unavailable fixed windows in orange and places chosen activities in blue. Red signals an overlap. The screen reports overlaps and commitment hours still without a window. Fixed duties were already excluded from the flexible-hour estimate; marking them does not subtract them twice. The grid is a rough check, not an exact timetable.
6. **Stress Test:** A local seeded generator samples 100 fictional weeks, one eligible event per sample, and shows how many exceed the current time cap plus the range of hours left. This count is **not** a personal probability. It includes scenario assumptions and a recovery suggestion.
7. **Final plan:** Page 1 shows chosen priorities, ongoing commitments, one-time actions, hours used/unallocated in the example busy week, schedule gaps, and effort status. **Check Windows** revisits the grid; **Check Tradeoffs** opens page 2. Page 2 checks whether each priority has a related chosen action, names up to three specific tradeoffs, gives a next action and a backup, and offers Back to Plan, Revise Map, and Play Again.

The user explicitly asked to **remove the Edit / Copy Plan feature**. It has been removed from the GUI and its supporting text-generation function. Do not reintroduce it as a default improvement. The user also explicitly asked **not to host the app**. Keep testing and bundles local unless they later change that instruction. No deployment is authorized by this handoff.

## 3. Exact game content and rules

`main/content.lua` contains four priorities, three chapters, and 12 opportunity cards:

| Opportunity | First chapter | Default cost | Cadence | Opens / role |
| --- | --- | ---: | --- | --- |
| Extra study blocks | Early | 5 h | Weekly | Opens Study group; supports Academic progress |
| Coding club | Early | 3 h | Weekly | Opens Club peer mentor and Small project; supports Belonging |
| Campus work shift | Early | 7 h | Weekly | Paid-work scenario; makes Shift runs late eligible |
| Protected downtime | Early | 3 h | Weekly | Supports Wellbeing; reserves time rather than creating capacity |
| Extra elective | Early | 6 h | Weekly | Optional academic workload; does not alone count as study support |
| Food pantry shift | Early | 4 h | Weekly | Opens Pantry project idea; supports Belonging |
| Study group | Midterms | 2 h | Weekly | Requires Extra study blocks; supports Academic progress |
| Club peer mentor | Midterms | 2 h | One-time | Requires Coding club; supports Belonging |
| Small project | Midterms | 4 h | Weekly | Requires Coding club; supports Career exploration |
| Career conversation | Midterms | 2 h | One-time | Supports Career exploration |
| Summer role search | Late | 5 h | One-time | Supports Career exploration |
| Pantry project idea | Late | 3 h | One-time | Requires Food pantry shift; supports Belonging |

Cards also have editable estimates, minimum hours where specified, effort values, explanatory copy, and prerequisite IDs. Consult the file before changing them. A prior realism review replaced vague terms such as “study rhythm” with concrete options and made the final review flag unsupported priorities. Existing required coursework is assumed to be outside the flexible-hour estimate; *Extra study blocks* are additional time.

`main/scenarios.lua` defines automatically generated extra events:

| Event | Cost | Eligibility |
| --- | ---: | --- |
| Shift runs late | 1–3 h | Only if Campus work shift was chosen |
| Deadline pileup | 2–4 h | Any playthrough |
| Travel delay | 1–2 h | Any playthrough |
| Unexpected errand | 1–2 h | Any playthrough |
| Group task follow-up | 1–2 h | Any playthrough |

The same event type is not drawn twice in one playthrough. Eligible types are selected with equal weight and the cost is uniform within its range. These are fictional bounds, not measured frequencies. `docs/scenario-assumptions.md` explains the method and caveats.

`main/sim.lua` owns the state and rules. A new state includes chapter, chosen cards, one-time chapter history, edited hour estimates, selected priorities, starting and current caps, effort tolerance, the random seed, event history, time-window placements, and fixed windows. `M.advance()` carries the current cap forward and deducts the next event; `M.hours()` counts active commitments for the current chapter; `M.schedule_report()` finds overlaps and unplaced hours; `M.review()` builds the priority/tradeoff explanation. Preserve those invariants when extending the game.

## 4. Architecture and files

| File | Responsibility |
| --- | --- |
| `game.project` | Defold title, 1280×720 display, input binding, HTML5 `downscale_fit` |
| `main/main.collection`, `main/atlas.go`, `main/atlas.gui` | Scene composition, GUI, world mesh, sound components |
| `main/atlas.gui_script` | Screens, labels, buttons, input, calls into the simulation, map state messages |
| `main/content.lua` | Opportunity and chapter copy/data |
| `main/sim.lua` | Time, effort, chapter, prerequisite, schedule, event, and review rules |
| `main/scenarios.lua` | Event library and hour ranges |
| `main/world.script`, `main/world.mesh`, `main/world.material`, shaders/buffer/camera files | Original procedural isometric 3D campus and animation |
| `input/game.input_binding` | Mouse click, Enter/Space, Escape, Up/Down, M |
| `audio/generate.py`, `audio/*.wav` | Three original short PCM cues: tap, path, surprise |
| `docs/how-to-use.md` | Weekly grid and final plan user guide |
| `docs/planning-audit.md` | Existing local checks and known real-life limits |
| `docs/playtest-guide.md` | Draft five-student, privacy-conscious playtest protocol |
| `docs/roadmap.md` | Iteration status and remaining work |

The world is a Defold mesh, not a 3D model imported from another engine. It has raised buildings, roofs/windows, swaying trees, a walking student, a peer encounter, and animated routes. The 3D scene is a stylized planning metaphor rather than a navigable open world. The GUI is Defold's built-in font and programmatically created boxes/text, which remains a likely visual polish target. Keep action costs and explanations legible if visual design changes.

There is no backend, account, persistence, external API call, analytics, or collection of personal data. The current surprise logic is local pseudorandom simulation, **not predictive AI**. A future AI layer would need a concrete job, validated bounds, and a server for credentials; a genuine personal forecast would also need consented data and evaluation. Do not imply those pieces already exist.

## 5. What has been done and verified

- Implemented the Defold project from the initial prototype through separate descriptive Git commits. `git log --oneline` shows the history. The latest iteration added original audio cues and M to mute, removed Edit / Copy Plan at the user's request, and kept the local HTML5 release.
- Fixed an early invalid Defold input enum (`KEY_ESCAPE`); the current binding uses `KEY_ESC`.
- Reworked the initial static planner into a scene-led campus map with 3D geometry, changing routes, a walking student, and peer interaction.
- Reworked surprise events so the game draws them automatically, uses realistic small hour ranges, and subtracts the second event from the already reduced cap rather than the original cap.
- Added a rough weekly placement grid and final priority audit, including explicit explanations when a selected priority has no corresponding action.
- Built in Defold 1.14.2 and made an optimized local HTML5 release in ignored `dist/wasm-web/TheOpportunityAtlas/`. A browser playthrough before the Edit / Copy removal covered setup, selecting a path, both random event weeks, and the final plan. The subsequent local rebundle completed after removing Edit / Copy. No public app URL exists, and there are no publishing files in `docs/`.
- `docs/planning-audit.md` records other checked scenarios. These checks establish basic function, **not** that actual students find the model realistic or easy to use.

The working tree had a pre-existing user change to `.gitignore`. Preserve it; do not overwrite or silently include it in another commit. Check `git status --short` before editing. The user prefers separate commits for iterations. Keep the playable app unhosted; treat source-repository submission as a separate hackathon step.

## 6. How to run and verify locally

1. Open `game.project` in Defold 1.14.2 or a compatible current editor.
2. Use **Project > Build** for the native desktop game. Read the **Build Errors** and **Console** panels if compilation fails.
3. Use **Project > Build HTML5** for Defold's editor-served browser preview. Alternatively, use **Project > Bundle > HTML5 Application**, select ordinary WebAssembly (`wasm`), **Release**, and an output directory such as `dist/`. The current local bundle is in `dist/wasm-web/TheOpportunityAtlas/`.
4. For a local bundle test, run `python3 -m http.server 8766 --directory dist/wasm-web/TheOpportunityAtlas` from the repository root and open `http://localhost:8766/` in a browser. Stop the server after testing. Defold HTML5 bundles need HTTP; double-clicking `index.html` is insufficient. This is **local testing**, not public hosting.
5. Exercise a full playthrough. Specifically check that a second surprise reduces the already reduced cap, a chosen weekly activity remains active in later chapters, a one-time activity stops using hours after its chapter, the final review flags unsupported priorities, and the first plan page has only **Check Windows** and **Check Tradeoffs**.
6. For every change, run a Defold build, inspect the runtime console, and check the affected screen visually at 1280×720 and a smaller desktop viewport. Only add tests that validate a real rule or risk; avoid tests that merely repeat implementation code.

Defold's [HTML5 manual](https://defold.com/manuals/html5/) documents the bundling and HTTP requirement.

## 7. User preferences and constraints for future work

- Keep the project a playable Defold game with visible map changes and understandable tradeoffs. Improve the game mechanic rather than turning it into a form.
- Make the hours, effort labels, options, and surprise events relatable and realistic. Explain assumptions and uncertainty. Do not treat a chosen priority as fulfilled unless the final plan shows a matching action and time.
- Keep the two surprise weeks automatic and random. Do not add an event-selection control.
- Keep cumulative hour reductions correct. A one-hour travel delay should not become a four-hour event.
- Keep the final plan and weekly check easy to understand. The grid's three-hour windows are coarse placeholders, and hours still unplaced must remain visible.
- Keep the app local for now. **Do not restore Edit / Copy Plan. Do not host the app.** Do not introduce accounts or collect personal data casually.
- Make improvements in iterations with separate commits, leaving the game runnable after each one. Preserve unrelated user changes.
- Use workshop/sponsor tools only where they serve the product and their actual capabilities are verified. Do not claim an integration or sponsor eligibility that is not implemented.

## 8. Workshop and hackathon context

Defold is the core product and supports the event's Best Game Made with Defold category. Formaloo is a possible tool for an optional post-play survey; no form has been created or published. Momen is not integrated. The public GradBuddy developer page appeared focused on financial planning, so no GradBuddy API call is present; verify documentation and relevance before considering it. Techniques from the Building with AI workshop can help draft or check scenarios, but the entrant must review them and disclose actual AI use. ProtoFlow and Doriax are outside the first version's natural scope.

As checked on December 21, 2026, the [official Cosmo Hacks page](https://cosmohacks.devpost.com/) says the theme is student/community life, requires a **public GitHub code repository**, a **two-to-three-minute demo video** that states the correct division at the start, a Devpost explanation, and disclosure/understanding of AI use. The deadline shown is **January 18, 2027, 4:00 PM CST**. Workshop attendance bonuses have their own verification. A public source repository requirement is separate from hosting the playable app; the user currently does **not** want app hosting. Recheck the official rules before submission, and do not infer the entrant's division from the fictional student profile.

## 9. Highest-value improvement work

1. **Independent usability playtest:** Use `docs/playtest-guide.md` with about five intended users. Observe without coaching. Record confusion about flexible hours, weekly vs one-time actions, fixed windows, effort, event consequences, and the final plan. Do not collect exact personal timetables. Change one recurring problem and document the result.
2. **Planning model review:** Ask whether a player can meaningfully estimate flexible hours after already required study and work. Review the 12 card descriptions and default/minimum hours with actual students. Check cases where a required job cannot simply be released. Consider a clearer distinction between commitments, one-time actions, and buffer.
3. **Weekly grid refinement:** Three-hour cells over-allocate activities like a five-hour study block into six hours and do not show exact dates. A later version could use smaller blocks or an explicit “rough placement” warning plus a more accurate remaining-hours calculation. Do not silently treat cell counts as exact available hours.
4. **Visual and accessibility review:** Check text fit at smaller windows, color contrast, keyboard navigation on every screen, and discoverability of controls. The current map is visually rich but many labels use the built-in monospaced font at small scales. Improve readability without obscuring time costs.
5. **Scenario quality:** Validate event language and bounds with students. Keep the automatic generator clearly labelled as fictional. Consider showing how to recover from an overload with a specific, feasible revision path.
6. **Submission preparation when requested:** Draft the demo, Devpost description, AI-use explanation, and public-source-repository checklist. Keep the playable app unhosted unless the user explicitly changes that preference.

## 10. Ready-to-paste task for another LLM

> You are improving the local Defold project The Opportunity Atlas at `/Users/brianlim/Desktop/CosmoHacks2026`. Read `docs/llm-handoff.md`, `README.md`, `docs/roadmap.md`, `docs/scenario-assumptions.md`, and the relevant source before editing. The game is a semester-planning scenario rehearsal with a procedural 3D campus, 12 opportunities, automatic random surprises, a rough weekly placement grid, and a two-page in-game final plan. Prioritize real student usability, realistic time/effort assumptions, and visible tradeoffs. Preserve cumulative surprise deductions and weekly-versus-one-time semantics. The user removed Edit / Copy Plan and does not want app hosting; do not restore or deploy either. Keep work local, preserve unrelated changes, implement one coherent iteration, compile in Defold, test the affected flow, and make a separate descriptive commit. Explain what changed, why, how it was checked, and remaining limitations. Ask for clarification only when a decision cannot be inferred from this handoff and the code.
