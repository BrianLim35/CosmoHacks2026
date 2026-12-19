# The Opportunity Atlas

A Defold game for first-year students rehearsing a semester plan. Players choose two priorities, explore opportunities, spend a limited weekly time budget, adapt to midterms and a family commitment, and leave with a draft plan. All numbers and outcomes are illustrative scenario assumptions, not predictions or advice.

## Current milestone: playable source prototype

This repository was an empty README before the Cosmo Hacks build window. The current code was added December 20, 2026 (Singapore time), within the official December 19, 2026–January 18, 2027 build window. The project compiled in Defold 1.14.2 through the editor's compile command after the second iteration. No HTML5 bundle or hosted demo has been produced yet.

Open `game.project` in the [Defold editor](https://defold.com/). Build and run from the editor. For a browser bundle, use **Project → Bundle → HTML5 Application**, then serve the output over HTTP. Defold's [HTML5 manual](https://defold.com/manuals/html5/) explains why opening `index.html` directly is insufficient.

Mouse: click priorities, map locations, and buttons. Keyboard: Up/Down selects an action, Enter or Space activates it, Escape closes a card. Keyboard focus needs a visible indicator in the next iteration.

## Architecture and rules

- `main/content.lua`: 12 opportunity records and three chapter events. Each card has ID, title, category, first available round, hours, energy load, benefit, uncertainty, takeaway, and an optional prerequisite.
- `main/sim.lua`: deterministic state transitions. Chosen hours are summed weekly. A choice that exceeds the current cap is rejected with an explanation. Events reduce the cap from 20 to 15 to 13 hours; a previously valid plan can become overloaded, and the player releases commitments before advancing. Releasing a prerequisite also releases dependent routes. Energy starts at 8 and is clamped to 0–10.
- `main/sim.lua` also prepares the final priority review. It checks whether each selected priority has a related, chosen activity with time reserved. An intention alone never counts as support. For academic progress, **Weekly study blocks** and **Study group** count; **Extra elective** adds academic workload but does not by itself show how existing coursework will be supported.
- `main/atlas.gui_script`: Defold GUI and input handling. The UI shows open, chosen, and locked places, card details, event feedback, and the closing plan.

The 20-hour opening budget is a **fictional example** of flexible time after essential activities and existing obligations. Each card reserves time within that budget; actual students should replace every estimate with their own schedule. The 0–10 energy reserve is a storytelling indicator, not a health measure. A midterm week and a busy late week temporarily reduce flexible time to 15 and 13 hours. The final screen describes that busy-week plan, not a fixed schedule for every week of a semester. The numbers are not sourced averages.

The revised opportunity wording follows [Cornell's guidance on regular study blocks and balanced schedules](https://lsc.cornell.edu/how-to-study/studying-for-and-taking-exams/guidelines-for-creating-a-study-schedule/) and [UC San Diego's advice to calendar coursework, breaks, and obligations](https://digitallearning.ucsd.edu/learners/learning-remotely/strategies.html). Those sources support the planning approach; they do not validate the fictional hour estimates.

There is no account, persistence, external API call, or collection of personal data. The ending has two pages: commitments and a priority/tradeoff review. It explicitly flags a selected priority without a related commitment, names paths left out, and gives a next action. **Revise Map** and **Play Again** remain available. The current profile and time limit are fixed; constraint editing, plan export, stronger keyboard accessibility, and more responsive events are next iterations. The closing plan is a draft displayed in game; it is not yet editable or copyable in the app.

## Workshop and integration decisions

**Defold:** Main engine and all gameplay are in Defold Lua. A successful HTML5 build still needs to be verified locally.

**GradBuddy:** The event links to its [Plan API page](https://uat.gradbuddy.io/developers), which currently describes student costs, grants, loans, a college plan, and a co-branded link. That financial planning scope does not yet fit this semester commitment scenario. No endpoint, authorization method, or terms were available in the accessible page, so no call is implemented and no sponsor eligibility is claimed. A future feature would require verified documentation, permission to use the API, and a server-side proxy so credentials never enter an HTML5 client. The game is complete without it.

**Formaloo:** An optional anonymous post-play survey could measure whether players can name a priority, tradeoff, overload risk, and next action. [Formaloo documents public form links](https://help.formaloo.com/en/articles/8410102-how-to-find-customize-share-your-form-s-public-url). Creating and publishing a form requires an account and a review of its privacy settings; no form is claimed here. Gameplay does not depend on it.

**Momen:** An optional companion could let a player edit and save their plan, but that would add account and privacy complexity. No Momen page is claimed. The in-game plan remains available without it.

**Building with AI:** Codex assisted with research, architecture, code, and draft copy. The builder must review and be able to explain these parts. No generated art or external asset has been used. Defold built-in font and materials are used.

ProtoFlow and Doriax are not in the game because this scenario needs neither hardware nor a second engine. Workshop attendance bonus depends on the event's attendance rules, not use in code.

## Submission status

The [official rules](https://cosmohacks.devpost.com/) require a public GitHub repository, a two-to-three-minute video naming the entrant's division at its start, a Devpost explanation, original work in the build window, and AI disclosure. This repo is not yet a complete submission. The entrant must confirm the correct division; it cannot be inferred from the game's fictional user.

## Reference inspiration

[Singapore 2050 — Climate Resilience Quest](https://devpost.com/software/singapore-2050-climate-resilience-quest) used a compact narrative world, a limited resource budget, deterministic intervention effects, visible changes, and a final scorecard. The Atlas applies that broad design pattern to student time commitments with original content and a different engine. None of that project's assets or code is used.
