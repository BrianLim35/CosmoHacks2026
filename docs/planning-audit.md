# Planning model and usability audit

Checked December 20, 2026 against the local Defold 1.14.2 HTML5 build. This is a scenario rehearsal, not a timetable, academic assessment, or prediction.

## Real-life interpretation

1. Before playing, estimate flexible hours **after** class meetings, required study, sleep, meals, commute, care, existing work, and other fixed duties. The default 20 hours is only a sample. The setup accepts 0–40 hours in one- or five-hour steps.
2. Choose two intentions. An intention does not automatically add an activity. The closing review flags selected priorities without a relevant action; it does not claim that a student has failed a priority. Existing activities outside the game may already support it.
3. Treat each card's hours and effort as a starting guess. Open it and change the hours before or after accepting it. Confirm the actual duration, travel, course workload, and eligibility before acting in real life.
4. Weekly commitments remain in future chapters. A one-time conversation, search, or meeting takes time only in the chapter when chosen. The closing plan separates these two kinds of action.
5. The first surprise subtracts from the starting estimate. The second subtracts from the reduced hours carried into the last chapter, never taking availability below zero. The game asks the player to revise a plan that no longer fits.
6. Effort markers are rough qualitative prompts, compared with the player's selected tolerance. They scale with edited hours. They do not diagnose fatigue, disability, or health. Protected downtime reserves time; it does not erase other demands.

## Walkthroughs verified in browser

| Case | Expected | Observed |
| --- | --- | --- |
| Choose extra study blocks, coding club, and protected downtime | Weekly hours total 11 | 11 hours shown in the first chapter |
| Add a two-hour career conversation in midterms | Count 13 hours in midterms, then remove its time cost next chapter | Conversation remained in one-time history; late-week allocation returned to 11 hours |
| Choose no academic action after selecting Academic progress | Ending explains the gap | Priority check showed “No action shown” and a next action |
| Set starting flexible time to 25 hours, then reach Midterms | Use 25 hours as the starting amount and subtract the generated event | Surprise screen showed 25 starting hours, a 4-hour event, and 21 available hours (December 21 build) |
| Start at 20 hours and advance through both surprises | Carry the first reduced amount into the second event and avoid a duplicate event type | Unexpected errand showed 20 − 2 = 18 hours; group task follow-up showed 18 − 1 = 17 hours (December 21 build) |

The Defold editor returned `success: true` with no issues for compile and HTML5 build. This does not establish usability with real students; no external playtest has been conducted.

## Remaining limits before real-life use

- The player can place activities into broad three-hour windows and mark fixed busy windows; the game detects overlaps at that resolution. It does not capture exact dates, shorter appointments, or a complete day-by-day calendar.
- It does not ask for actual course credits, deadlines, wages, commute times, or income needs. A campus work shift may be necessary and cannot always be released; the game presents releasing it only as a scenario choice.
- The fictional events draw hour amounts from illustrative ranges. Real weeks vary; the player should review their own calendar and obligations.
- Effort tolerance is a personal reflection aid. The labels and card estimates have not been validated with users.
- The HTML5 build opens an editable plan text panel that players can select and copy. It does not save the plan or synchronize edits back into the game. The native build still shows only the in-game plan.
- Keyboard focus has a visible indicator, but independent accessibility testing remains to be done.
