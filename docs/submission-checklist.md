# Submission checklist

Deadline (from the official site, to be re-checked by the entrants): **18 January 2027, 4 PM CST** (19 January, 6 AM Singapore time). Sources: [cosmohacks.com](https://www.cosmohacks.com/), [rules](https://cosmohacks.devpost.com/rules), [judging](https://www.cosmohacks.com/judging.html).

Nothing here has been submitted, published or deployed. Every box is for the entrants to tick.

## Required

- [ ] Repository is public (or will be at submission) and `main` holds the submitted version.
- [ ] Devpost project page: what it is, how it was built, challenges, what was learned.
- [ ] Video, 2 min 55 s (the rules page asks for two to three minutes), watched and listened to by both entrants, naming the College+ division at the start ([demo script](demo-script.md)).
- [x] Division: College+ (confirmed by Guo Hao, 24 December 2026).
- [ ] AI-use disclosure (draft below) reviewed and edited by the entrants, and checked against the event's own AI rules.
- [ ] Work done within the build window; earlier work, if any, declared.
- [ ] Both team members listed, in the same division (teams of up to four).
- [ ] Division and country set on Devpost, and the event Discord joined (the site asks for this before prizes).
- [ ] Licence chosen for the repository, or a decision to leave it out ([third-party material](third-party.md)).
- [ ] The Defold track considered: the site lists one for games made with Defold.

## Recommended

- [ ] A playable build that judges can open: either instructions to build and serve locally (README "Run it"), or a hosted HTML5 build ([web release](web-release.md); the package is ready). Hosting is a publishing decision for the entrants.
- [ ] Screenshots on Devpost: campus, planner, a decision with cost lines, results.
- [ ] Run `python tests/run_tests.py` and a release build on the final commit.
- [ ] Play one full semester on the final release build.
- [ ] Decide on the legacy `main/` folder (see the handover; it is not loaded by the game).

## Judging categories: where the game stands

Each is worth 20 points.

| Category | Strengths | Gaps |
|---|---|---|
| Creativity / originality | You play as yourself: plan a semester, then live it on the campus and inside its buildings; the locked plan is scored against reality; hidden true effort; contingency placement matters; a student's hope and remembered visits | Theme of planning is familiar; the hook must be shown quickly in the video |
| Functionality | Full 14-day semester, a to-do list that carries unfinished work over, events, reviews, results, next semester, restart; saves; keyboard and mouse; a guided practice semester | No human playtest recorded yet |
| Technical implementation | Pure-Lua deterministic simulation on a minute clock, checksummed locked timetable, over 500 headless tests, each run on Lua 5.1 and LuaJIT, a balance simulator that plays many strategies over 1000 seeds; procedural campus with materials drawn in the shader, day and night, and a crowd, measured at about 165 fps on one Windows laptop before the rooms were added; [a guide for explaining it](how-it-was-built.md); panel text mirrored for screen readers; a save with even one wrong bit is noticed and recovered | Tested in Chrome and Edge on one machine; not in Firefox or Safari |
| Impact / theme fit | Teaches estimation, contingency and sustainable pacing, and compares semesters; in simulation the advice helps every kind of planner tried ([learning](learning.md)); no personal data | No evidence yet that it changes real habits; say so honestly |
| Presentation | Readable panels, consistent wording, distinct buildings, people on the campus, day-night lighting, a drawn timetable, charts of the semester | Low-poly by design; little sound, and nobody has judged it by ear; the video carries most of the presentation |

## AI-use disclosure (draft for the entrants to edit)

> We used AI coding assistants during development. OpenAI Codex helped with early research, architecture and draft code. Claude Code (Anthropic) helped implement and test the minute-clock semester simulation, scoring, user interface, documentation and the balance simulator, under our direction and review. ChatGPT helped review pull requests and verify the rules. All game content is fictional. The game uses no AI image or audio generators and no third-party art or sound: the campus and the three short sounds are made by code, much of it written with AI help, with Defold's built-in font and materials.
>
> The demo video was also made with AI help. Its narration is computer-generated with Kokoro, a free AI text-to-speech voice, and is not our own voice. Claude Code helped write the narration script, and wrote the program that played the real game, recorded it and added the titles, captions and voice. The footage is the real game in one unbroken take.
>
> We reviewed the code and can explain how it works.

The entrants should check that every statement is true for them, and add anything else they used.
