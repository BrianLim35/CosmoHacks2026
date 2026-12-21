# The Opportunity Atlas

A Defold game for first-year students rehearsing a semester plan. Players choose two priorities, explore opportunities, spend a limited weekly time budget, adapt to midterms and automatically generated surprises, and leave with a draft plan. All numbers and outcomes are illustrative scenario assumptions, not predictions or advice.

## Current milestone: playable atlas with surprise scenarios

This repository was an empty README before the Cosmo Hacks build window. The current code was added December 20, 2026 (Singapore time), within the official December 19, 2026–January 18, 2027 build window. The project compiled in Defold 1.14.2 and an HTML5 build loaded through the editor's local server. No public hosted demo has been produced yet.

Open `game.project` in the [Defold editor](https://defold.com/). Build and run from the editor. For a browser bundle, use **Project → Bundle → HTML5 Application**, then serve the output over HTTP. Defold's [HTML5 manual](https://defold.com/manuals/html5/) explains why opening `index.html` directly is insufficient.

Mouse: begin on the welcome screen; choose two priorities; set flexible hours and effort tolerance; select a map location; adjust its sample hours with −/+; take or release a commitment; use **Check Week** to place activities into three-hour windows and mark fixed busy time; advance chapters; review both plan pages. Midterms and late semester each apply a random surprise without asking the player to select it. The final plan has **Edit / Copy Plan** in HTML5, which opens editable text that can be selected and copied into notes. Keyboard: Up/Down moves the visible focus outline, Enter or Space activates the focused action, Escape closes a card. Locked places can be inspected to see what opens them.

See [how to use the weekly check and final plan](docs/how-to-use.md) for the time-window meanings, fixed-time mode, overlap colors, and browser copy steps.

## Architecture and rules

- `main/content.lua`: 12 opportunity records and three chapter events. Each card has ID, title, category, first available round, hours, estimated effort, benefit, uncertainty, takeaway, optional prerequisite, and either weekly or one-time cadence.
- `main/sim.lua`: deterministic state transitions. The player sets 0–40 flexible hours per week after fixed commitments and essential needs, using one or five hour steps, and can revise each card's sample duration. Chosen weekly activities continue using time in later chapters; one-time activities use hours only in their chosen chapter. A choice that exceeds the current week's cap is rejected with an explanation. Automatically generated surprises subtract from the hours currently available, so their effects carry forward instead of resetting to the starting estimate; availability stops at zero. A previously valid weekly plan can become overloaded, and the player releases or revises commitments before finishing. Releasing a prerequisite also releases dependent choices that have not already happened.
- `main/sim.lua` also prepares the final priority review. It checks whether each selected priority has a related, chosen activity with time reserved. An intention alone never counts as support. For academic progress, **Extra study blocks** and **Study group** count; **Extra elective** adds academic workload but does not by itself show how existing coursework will be supported.
- `main/atlas.gui_script`: Defold GUI and input handling. The UI shows open, chosen, and locked places, card details, event feedback, and the closing plan.
- `main/world.script`, `main/world.mesh`, and `main/world.material`: procedural isometric 3D campus mesh and shader. Buildings have raised fronts, roofs, and windows; trees sway; a student walks to the selected location and meets a waving campus peer. Raised destinations represent locked, open, and chosen paths. Choosing a prerequisite animates its route; chapter changes animate newly available places. Signs sit above the buildings and longer card text is left aligned for readability.
- `main/scenarios.lua` and `main/sim.lua`: a local event library and a 100-week stress test. Each new playthrough gets its own random seed; Midterms and late semester automatically draw and apply one eligible disruption with a random cost. The player responds by revising their commitments. Results are scenario rehearsals, not predictions; see [scenario assumptions](docs/scenario-assumptions.md).
- `main/sim.lua` also tracks a rough weekly time grid: seven days with morning, afternoon, and evening three-hour windows. Players can mark windows blocked by fixed duties and place chosen activities into other windows. The game flags overlapping windows and commitment hours still without a window. Fixed duties are already excluded from the flexible-hour estimate and are **not subtracted twice**. These windows are placeholders, not exact appointments or a complete calendar.

The default 20-hour opening budget is a **fictional example** of flexible time after classes, required study, sleep, travel, care, and existing work. Players can change it in one-hour or five-hour steps, and change the hours on individual cards. The game does not verify a calendar; actual students should replace every estimate with their own schedule. Effort is a qualitative check against the player's own low, medium, or high tolerance selection. The 0/1/2 effort markers on cards are rough assumptions, scaled when the player changes hours, and are not a measurement of health, character, or productivity; protected downtime reserves time but does not magically increase capacity. The final screen describes a busy-week plan, not a fixed schedule for every week of a semester. The numbers are not sourced averages.

The revised opportunity wording follows [Cornell's guidance on regular study blocks and balanced schedules](https://lsc.cornell.edu/how-to-study/studying-for-and-taking-exams/guidelines-for-creating-a-study-schedule/) and [UC San Diego's advice to calendar coursework, breaks, and obligations](https://digitallearning.ucsd.edu/learners/learning-remotely/strategies.html). Those sources support the planning approach; they do not validate the fictional hour estimates. See the [planning audit](docs/planning-audit.md) for checked flows and the [roadmap](docs/roadmap.md) for the remaining iterations.

There is no account, persistence, external API call, or collection of personal data. The ending has two pages: ongoing and one-time actions, then a priority/tradeoff review. It explicitly flags a selected priority without a related commitment, names paths left out, and gives a next action. Applied surprises are reflected in the available hours and tradeoff review. **Revise Map** and **Play Again** remain available. The current profile is fictional; screen reader support and automatic saving remain later work. The HTML5 build opens the plan in an editable text panel so players can correct dates and copy it into their own notes. The native Defold build still displays the in-game plan without that browser text panel.

## Workshop and integration decisions

**Defold:** Main engine and all gameplay are in Defold Lua. The HTML5 build has loaded and been played through on the editor's local server; public hosting remains to do.

**GradBuddy:** The event links to its [Plan API page](https://uat.gradbuddy.io/developers), which currently describes student costs, grants, loans, a college plan, and a co-branded link. That financial planning scope does not yet fit this semester commitment scenario. No endpoint, authorization method, or terms were available in the accessible page, so no call is implemented and no sponsor eligibility is claimed. A future feature would require verified documentation, permission to use the API, and a server-side proxy so credentials never enter an HTML5 client. The game is complete without it.

**Formaloo:** An optional anonymous post-play survey could measure whether players can name a priority, tradeoff, overload risk, and next action. A [five-student playtest guide](docs/playtest-guide.md) now includes draft questions for a Formaloo form. [Formaloo documents public form links](https://help.formaloo.com/en/articles/8410102-how-to-find-customize-share-your-form-s-public-url). Creating and publishing a form requires an account and a review of its privacy settings; no form is claimed here. Gameplay does not depend on it.

**Momen:** An optional companion could let a player edit and save their plan, but that would add account and privacy complexity. No Momen page is claimed. The in-game plan remains available without it.

**Building with AI:** Codex assisted with research, architecture, code, and draft copy. The builder must review and be able to explain these parts. No generated art or external asset has been used. Defold built-in font and materials are used.

ProtoFlow and Doriax are not in the game because this scenario needs neither hardware nor a second engine. Workshop attendance bonus depends on the event's attendance rules, not use in code.

## Submission status

The [official rules](https://cosmohacks.devpost.com/) require a public GitHub repository, a two-to-three-minute video naming the entrant's division at its start, a Devpost explanation, original work in the build window, and AI disclosure. This repo is not yet a complete submission. The entrant must confirm the correct division; it cannot be inferred from the game's fictional user.

## Reference inspiration

[Singapore 2050 — Climate Resilience Quest](https://devpost.com/software/singapore-2050-climate-resilience-quest) used a compact narrative world, a limited resource budget, deterministic intervention effects, visible changes, and a final scorecard. The Atlas applies that broad design pattern to student time commitments with original content and a different engine. None of that project's assets or code is used.
