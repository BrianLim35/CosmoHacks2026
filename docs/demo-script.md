# Demo script (2-3 minutes)

A suggested order for the submission video. The rules ask for the division to be named at the start; the entrant must say which one. Record the release build at 1280x720 or larger, with a save that is ready at each step (see "Preparing" below) so nothing has to be typed on camera.

| Time | Show | Say (roughly) |
|---|---|---|
| 0:00-0:15 | Title bar and campus | Name, division. "Students plan a semester, then find out how good the plan was. The Opportunity Atlas makes that loop a game." |
| | *(option)* **Show me** on the opening screen: the practice semester reaches results in about a dozen presses, which suits a live demo better than a full semester | "Three practice days teach the loop by playing it." |
| 0:15-0:40 | Create a student (Activities), the profile summary | "You build a fictional student: course load, a weekend job, a commute. These become fixed commitments." |
| 0:40-1:10 | Guess the essay against the five other students, on camera, then the timetable: Quick plan, add a contingency block, Review and lock | "You guess how long each task takes, from what five other students needed; the real effort is hidden. You build a day-by-day timetable, add contingency for overruns, and lock it. Warnings never stop you." |
| 1:10-1:45 | Activities: Follow the plan; a "Scheduled time used up" question; one event with its cost lines | "Then you live it on a minute clock. When work runs over, you choose: contingency, free time, borrowed time, or stop. Surprises arrive, and each option says what it costs." |
| 1:45-2:20 | Semester results: the score and what each part cost, **Compare** (plan beside what happened), Lessons | "At the end it compares your original plan with what happened: estimation, coverage, following the plan, contingency placement, sustainability. The lessons carry into the next plan." |
| 2:20-2:45 | Next semester: a changed assignment and the "last time" hint | "The next semester changes the work, so you apply the lesson rather than copy the plan." |
| 2:45-3:00 | Campus again, in the evening (windows lighting up, students about), and one campus activity | "Built in Defold, pure Lua simulation, tested over thousands of simulated students, saved only in the browser. No accounts, no real data." |

## Preparing

- Build release (`bash scripts/build_html5.sh`) and serve locally.
- Play one semester in advance to reach results quickly, or use **Follow the plan** on camera (a day takes one press).
- Turn **Tips** off in Profile if they cover what you are explaining.
- Spend the most time on two pictures: your guess beside the five students, and **Compare**. They carry the idea; the middle days are mostly buttons.
- Say the word "opportunity" where it is true: accepting an application or a hackathon takes hours the plan did not have.
- Do not show the browser address bar or any personal tabs.

## What not to claim

- That the game measures mental health, or that it changes real study habits (no study has shown that).
- Sponsor integrations (none are implemented).
- That players improved: only simulated students have been compared ([learning](learning.md)).
- Human playtest results unless they actually happened.
