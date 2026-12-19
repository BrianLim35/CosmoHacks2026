# Planning model and usability audit

Checked December 20, 2026 against the local Defold 1.14.2 HTML5 build. This is a scenario rehearsal, not a timetable, academic assessment, or prediction.

## Real-life interpretation

1. Before playing, estimate flexible hours **after** class meetings, required study, sleep, meals, commute, care, existing work, and other fixed duties. The default 20 hours is only a sample. The setup accepts 0–40 hours in one- or five-hour steps.
2. Choose two intentions. An intention does not automatically add an activity. The closing review flags selected priorities without a relevant action; it does not claim that a student has failed a priority. Existing activities outside the game may already support it.
3. Treat each card's hours and effort as a starting guess. Open it and change the hours before or after accepting it. Confirm the actual duration, travel, course workload, and eligibility before acting in real life.
4. Weekly commitments remain in future chapters. A one-time conversation, search, or meeting takes time only in the chapter when chosen. The closing plan separates these two kinds of action.
5. The midterm and family events are hypothetical busy weeks. They reduce flexible time by five and two more hours relative to the player's starting estimate, never below zero. The game asks the player to revise a plan that no longer fits.
6. Effort markers are rough qualitative prompts, compared with the player's selected tolerance. They scale with edited hours. They do not diagnose fatigue, disability, or health. Protected downtime reserves time; it does not erase other demands.

## Walkthroughs verified in browser

| Case | Expected | Observed |
| --- | --- | --- |
| Choose extra study blocks, coding club, and protected downtime | Weekly hours total 11 | 11 hours shown in the first chapter |
| Add a two-hour career conversation in midterms | Count 13 hours in midterms, then remove its time cost next chapter | Conversation remained in one-time history; late-week allocation returned to 11 hours |
| Choose no academic action after selecting Academic progress | Ending explains the gap | Priority check showed “No action shown” and a next action |
| Choose 15 weekly hours of commitments, then reach the 13-hour late week | Show overload and require revision | Red time warning appeared; releasing the campus shift cleared it |
| Set starting flexible time to 15 hours; edit study from five to four hours | Use the edited cost in map and plan | Plan listed four hours and 4/8 hours used in the late week |

The Defold editor returned `success: true` with no issues for compile and HTML5 build. This does not establish usability with real students; no external playtest has been conducted.

## Remaining limits before real-life use

- The player enters one weekly total, not a day-by-day calendar. The game cannot detect two activities scheduled at the same time.
- It does not ask for actual course credits, deadlines, wages, commute times, or income needs. A campus work shift may be necessary and cannot always be released; the game presents releasing it only as a scenario choice.
- The fictional events subtract fixed hour amounts. Real weeks vary; the player should review their own calendar and obligations.
- Effort tolerance is a personal reflection aid. The labels and card estimates have not been validated with users.
- The plan remains in the game window; copy, export, save, and edit outside the card-hour controls are not implemented.
- Keyboard focus has no visible indicator yet. Mouse use was verified; keyboard navigation needs a dedicated accessibility pass.
