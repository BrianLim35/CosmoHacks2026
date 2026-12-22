# Real-plan progression and saving

This covers the player's **real** tasks (planner/, save/, ui/screens/). It is
separate from the fictional story mode and from the original semester rehearsal
(main/), whose rules are unchanged.

## What earns progress

| Action | Reward | Limits |
| --- | --- | --- |
| Finish a task | +10 Time management (+6 if done after its planned day) | Pays once per task; at most 5 finishes per day count |
| Partly finish | +4 now, topped up to the full amount if finished later | Same as above |
| Academic task done by its due date | +5 Academic planning | Once per task |
| Career task done | +5 Career preparation | Once per task |
| Protected rest or exercise kept | +8 Personal wellbeing | Once per day |
| Move a due-today or overdue task | +3 Adaptability | 3 per day; moving future tasks earns nothing |
| Complete a weekly review | +20 Sustainable productivity, lights a campus lamp | Once per week |

Never rewarded: task length, hours worked, or adding many tasks. Skipping a
task, marking a rough day, undoing a check-in or deleting a task never removes
earned XP, place levels or achievements.

## Campus reflects real progress

* Place level 1, 2 and 3 after 1, 4 and 10 distinct days with a finished task
  of that place's kinds (flower boxes, roof flag, banner).
* One plaza lamp per completed weekly review; garden flowers per rest day kept.
* Building signs show the level and how many tasks there are due today.

## Rough days

A rough day (Unwell, Family, Transport, Other) halves that day's flexible
capacity for overload warnings. It never counts against the player.

## Saving

* Local only: `sys.save` (IndexedDB on HTML5). No account, no network.
* The save has separate `real` and `story` sections; story events never write
  to `real`.
* On load every entry is validated. Unreadable entries are skipped one by one,
  the player is told how many, and the original file is copied to a backup
  file first. A save from a newer version is flagged.
* Clearing the browser's site data deletes the save. Backup and restore
  (separate from the removed Copy/Export Plan) is a pending decision.

## Honesty

Progress is self-reported and not verified. The game does not claim to measure
productivity or wellbeing.
