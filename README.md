# The Opportunity Atlas

A Defold game about planning a university semester. You play as yourself: say a little about your own semester, estimate how long each piece of coursework will take, build a day-by-day timetable for a compressed two-week semester, and lock it. Then you live it: work, classes, shifts and rest run almost instantly on a simulated clock, tasks take as long as they really take (which you cannot see in advance), and surprises arrive on their own. At the end the game compares your original plan with what happened and gives you lessons for the next semester's plan.

Everything in the game is fiction and all numbers are illustrative. It never reads or stores real personal data.

## Run it

- **Editor:** open `game.project` in [Defold](https://defold.com/) 1.14.2 and choose **Project > Build HTML5** (or **Project > Build** for desktop).
- **Command line:** `bash scripts/build_html5.sh` builds a release bundle into `dist/html5/` with Defold's `bob.jar` (JDK 25 needed; set `BOB` and `JAVA` if they are not on the default paths; `VARIANT=debug` for a debug build). Serve it over HTTP, for example `python -m http.server -d "dist/html5/TheOpportunityAtlas"`, and open the address. Defold's [HTML5 manual](https://defold.com/manuals/html5/) explains why opening `index.html` directly does not work.
- **Tests:** `python -m pip install -r tests/requirements.txt`, then `python tests/run_tests.py`. Every test runs under Lua 5.1 and LuaJIT 2.1. `python tests/run_balance.py 1 100` compares twenty-seven kinds of student and plan over the same seeds.
- **Web package:** `python scripts/package_web.py` checks the release build and packs it for a web host; `python scripts/package_web.py serve` plays the package locally. See [web release](docs/web-release.md). Nothing is hosted yet.

The game saves in the browser (IndexedDB). A private window starts fresh.

## How to play

| Key | Does |
|---|---|
| W A S D or arrows, or click the ground | Walk |
| Q / E, mouse wheel | Turn and zoom the view |
| F or Enter at a door, or click a sign | Enter a building |
| 1-5 | Campus, Schedule, Activities, Performance, Profile |
| Tab, Shift+Tab or arrows, Enter | Move between buttons and press them; Enter alone presses the panel's main button |
| On the timetable | Arrows move the block, Enter books it, - and + set its length, Q and E choose the work, Backspace removes, F goes to the review |
| T, or the button at the bottom right | **Fast forward**: the locked plan plays by itself, in sight, and waits for you at every choice; T again stops it |
| Esc | Back; on the campus, the pause menu |

New players are offered a three-day **practice semester** with a guide. It never touches the real save, and Esc on the campus opens it again.

1. **About you** (Activities, or the Atlas Board). A name if you like, then what is closest to your own life: course load, job, commute and family duties decide the fixed commitments.
2. **Estimate** each task part by part. Then the game shows what the same task took five other students, and you keep or change your guess; how long it takes yours is hidden.
3. **Build the timetable** (Schedule): pick a day, an activity, a start time and a length, then add it. **Quick plan** makes a starting point. Add **Contingency** blocks (spare time for work that runs long) and **Free time**.
4. **Review and lock.** See where all your hours go. Warnings never block you. Once locked, the timetable never changes.
5. **Live it.** Walk to a building, go in and choose what to do: you see yourself doing it while the clock jumps to the end. The **To do** card shows what is outstanding; study you planned and did not do is carried over and piles up. Or use Activities: **Start** runs time to the next point that needs you; **Follow the plan** keeps going until something needs you. When work runs past its planned time, the game stops and asks: use contingency or free time, give up another planned activity, keep going in unplanned time, or stop. Every choice ends exactly where it says. When a task no longer fits the time booked for it, **What gives?** makes you choose: cut back or drop something else, hand in less, ask for more days, or keep it all.
   In free time, **campus activities** (friends, feedback, a mock interview) are there to find. They are never scored.
6. **Events** happen by chance from day 2: invitations you can decline, and disruptions you cannot. Each option says what it costs now and what it adds later.
7. **Weekly reviews** on days 7 and 14, then **semester results**: eight scores, your estimates against what each task needed, what each score cost, ranked lessons, and the moments worth remembering. The lessons appear when you plan the next semester.
8. **Next semester** has a shape of its own (exams, a big project, a full timetable or a student play). **Restart semester** and **Change about you** (Profile) ask before leaving a semester in progress and keep it in the history as unfinished.

See [how to use](docs/how-to-use.md) for a fuller guide, [minute-clock semester](docs/minute-clock-semester.md) for the exact rules, [how it was built](docs/how-it-was-built.md), [does the feedback teach?](docs/learning.md), the [playtest guide](docs/playtest-guide.md) and the [roadmap](docs/roadmap.md).

## Architecture

- `app/`: the bootstrap collection. `campus/`: the 3D campus (procedural meshes, movement, labels) and `campus.gui_script`, which presents the semester.
- `story/`: the semester simulation, pure Lua with no engine calls. `sim.lua` (clock, runner, decisions, days, saving), `timetable.lua` (draft and checksummed locked baseline), `events.lua` (situations), `evaluate.lua` (reviews, scores, lessons), `content.lua`, `profile.lua`, `clock.lua`.
- `ui/`: panels drawn with Defold GUI. `save/`: local save with validation, a last good copy, and a guard against two open tabs.
- `tests/`: headless tests and the strategy simulator (`balance.lua`).
- `main/`: the earlier weekly-hours prototype. It is no longer loaded by the game.

There is no account, backend, analytics or external API call.

## Workshop and integration decisions

**Defold:** Main engine and all gameplay are in Defold Lua. The HTML5 build has loaded and been played through locally. The app is not hosted.

**GradBuddy:** The event links to its [Plan API page](https://uat.gradbuddy.io/developers), which currently describes student costs, grants, loans, a college plan, and a co-branded link. That financial planning scope does not yet fit this semester commitment scenario. No endpoint, authorization method, or terms were available in the accessible page, so no call is implemented and no sponsor eligibility is claimed. A future feature would require verified documentation, permission to use the API, and a server-side proxy so credentials never enter an HTML5 client. The game is complete without it.

**Formaloo:** An optional anonymous post-play survey could measure whether players can name a priority, tradeoff, overload risk, and next action. A [five-student playtest guide](docs/playtest-guide.md) now includes draft questions for a Formaloo form. [Formaloo documents public form links](https://help.formaloo.com/en/articles/8410102-how-to-find-customize-share-your-form-s-public-url). Creating and publishing a form requires an account and a review of its privacy settings; no form is claimed here. Gameplay does not depend on it.

**Momen:** An optional companion could let a player edit and save their plan, but that would add account and privacy complexity. No Momen page is claimed. The in-game plan remains available without it.

**Building with AI:** Codex assisted with research, architecture, code, and draft copy. Claude Code (Anthropic) assisted with the minute-clock semester, the campus art and interface code, the practice semester, the tests and the documentation. ChatGPT assisted with reviewing pull requests and checking the rules. The builder must review and be able to explain these parts. The game contains no output from image or audio generators: its campus and its three short sounds are made by code, much of it written with AI help. The demo video is narrated by an AI text-to-speech voice (Kokoro). Defold's built-in font and materials are used; see [third-party material](docs/third-party.md).

ProtoFlow and Doriax are not in the game because this scenario needs neither hardware nor a second engine. Workshop attendance bonus depends on the event's attendance rules, not use in code.

## Submission status

The [official rules](https://cosmohacks.devpost.com/) require a public GitHub repository, a two-to-three-minute video naming the entrant's division at its start, a Devpost explanation, original work in the build window, and AI disclosure. This repo is not yet a complete submission. The entrants are in the College+ division. See the [submission checklist](docs/submission-checklist.md) (with a draft AI disclosure) and the [demo script](docs/demo-script.md).

## Reference inspiration

[Singapore 2050 — Climate Resilience Quest](https://devpost.com/software/singapore-2050-climate-resilience-quest) used a compact narrative world, a limited resource budget, deterministic intervention effects, visible changes, and a final scorecard. The Atlas applies that broad design pattern to student time commitments with original content and a different engine. None of that project's assets or code is used.
