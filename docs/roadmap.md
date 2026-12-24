# Roadmap

Updated 24 December 2026 after batch 4.12. Deadline: **18 January 2027, 4 PM CST / 19 January, 6 AM Singapore**. The earlier roadmap described the weekly-hours prototype in `main/`; it is in the git history.

## Where the game is

One complete loop: create a student, estimate, plan and lock a 14-day semester, live it on a minute clock, read the results, plan the next one. A three-day practice semester teaches it. The campus offers unscored activities in free time. It saves in the browser and needs no account.

Everything below has been checked by automated tests and by scripts playing the release build in Chrome and Edge. **No person outside the team has been recorded playing it yet.** That is the largest unknown.

## 1. Before submission (must)

| Item | Who | Done when |
|---|---|---|
| Three to five people play once, unaided, following the [playtest guide](playtest-guide.md) | Guo Hao, Brian | Notes on where each one stopped or misread something |
| Fix what at least two of them stumble on | whoever is free | Fixes merged to testing, tests pass |
| Choose the division; decide whether judges get a playable link (the [package](web-release.md) is ready) | both | Decided and written in the [checklist](submission-checklist.md) |
| Record the video from the [demo script](demo-script.md) | the entrant | Two to three minutes, division named at the start |
| Devpost text, screenshots, AI disclosure | the entrant | Reviewed by both |
| Merge testing into main | Brian | Release build made from main plays through once |

## Being tried, not in the game

Two prototypes wait for a decision by both entrants, on their own branches: `experiment/personal-aspirations` (a goal with dates and hours of its own that competes with coursework, never scored) and `experiment/quick-plan-assistance` (how much Quick plan should decide for the player).

## 2. Worth doing if the playtest leaves time

- Tune pacing and scores from what players do, not from simulated students.
- Decide whether reserving a very large contingency (14 hours) should cost more; it still scores about 92.
- Test on a slow or integrated-graphics laptop, and in Firefox and Safari. Only Chrome and Edge on one Windows laptop have been tried.
- Listen to the sound cues on real speakers; only their wiring has been checked.
- Test the page mirror with a real screen reader.

## 3. After the hackathon

- Move the old prototype (`main/`) and its two tests out of the way.
- Longer or differently shaped semesters, more situations, more characters.
- A classroom use: compare plans in a group discussion. This needs a teacher's input first.

## Not planned

Money systems, a fully simulated living campus, accounts, cloud saves, sponsor integrations without a real use, and any claim to measure mental health or predict grades.
