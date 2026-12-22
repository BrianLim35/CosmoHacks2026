# One playable semester: minute clock, locked timetable, near-instant execution

This replaces the earlier hour-based story mode, Surprise Week, the Rehearsal
selector and the personal-planner entry points. There is now one route: the
Atlas Board / Activities tab starts a fictional student, **Schedule** plans the
whole semester, locking it starts execution, **Activities** runs it, and
**Performance** shows how the original plan held up.

Everything is fiction. Nothing measures the player's real life or mental health.

## Journey

1. **Create a student** (Activities or the Atlas Board). Profile fields: course
   load, part-time job, commute, family duties, goal. The setup screen lists the
   concrete effects (fixed lectures, shifts, pickups, commute blocks).
2. **Plan the semester** (Schedule, three steps).
   1. *Estimates*: one per task, in 15-minute steps, with a clue, a typical
      range and (in a later semester) last time's estimate and what it needed.
   2. *Timetable*: 14 days, start and end times on a 15-minute grid, free time
      and contingency as explicit blocks, recurring blocks (weekly, Mon-Fri).
      Fixed commitments are shown and cannot be moved. Invalid times, overlaps
      and days over eight scheduled hours are refused. Risky but possible plans
      are allowed, with warnings (missing allocation, overload, little contingency).
   3. *Confirm*: one explicit lock.
3. **Execute** (Activities). One *Start* button runs to the next meaningful
   boundary. Decisions and surprises appear when they arise.
4. **Weekly reviews** at the end of days 7 and 14 (read-only). Day 14 folds the
   final week into the results.
5. **Results**: original versus actual per task, scores, lessons. *Plan next
   semester* creates a fresh, editable plan for the same student; previous
   estimates and lessons are shown while planning.

## Rules

* **One clock**: integer minutes. 24:00 is day end. Nothing uses wall-clock time;
  the UI only animates between two simulated moments.
* **Boundaries**: a run stops at the earliest of: early completion, a scheduled
  slot end, a fixed commitment, an event, midnight, a decision, or the semester end.
  Simultaneous boundaries resolve in that order; none is skipped.
* **Menus, reading, exploring** cost no time. There is no travel model: places
  only gate what is offered (documented limitation).
* **Overrun**: before spending time past a slot, the run stops and offers: stop,
  use contingency, use free time, or give up a named eligible activity. Nothing
  cascades between pools, and fixed obligations are protected.
* **Hidden effort**: each task's true need is seeded, independent of the
  estimate, stored with the story (stable across reloads) and never shown to
  the UI before results.
* **Immutable plan**: the confirmed timetable is frozen with a checksum. All
  `plan_*` functions return `LOCKED` afterwards. Deviations are recorded
  separately (segments, choices, overlays such as an extra shift).
* **Events**: seeded daily rolls (45% a day, at most 5, at least 2 days apart,
  never day 1), filtered by context (an extra shift needs a job; a teammate
  problem needs the active group project). Optional events can be declined;
  unavoidable ones must be answered and their lost time is forgiven once.

## Time transition and lighting

`story/clock.transition_seconds` returns at most one second whatever the
duration, and zero with reduced motion. `clock.light(minute)` interpolates the
tint and haze for morning, afternoon, evening and night; the campus shader
multiplies the baked vertex colours by `tint` and fogs towards `haze`. The
simulation completes first; the animation is cosmetic.

## Save handling

* Story save version 3. Draft (`planning`), `locked` and `finished` are all kept.
* A story from the old hour-based version is **archived verbatim** in
  `story_archive` (read-only, with a backup file); it is never reset or unlocked.
* A baseline that fails its checksum makes the story unreadable rather than
  silently repaired.
* Finished semesters are summarised in `story_history` when the next one starts.
* Settings gain `tips_off` and `tips_seen`.

## Provisional tuning (not validated by playtesting)

* Effort spreads per task (`story/content.lua` `COURSEWORK`), e.g. essay
  1.0 to 1.7 times the typical hour.
* Score weights (`story/evaluate.lua`): estimation .20, adherence .15,
  important work .15, deadlines .15, contingency .10, sustainability .15,
  unexpected .10.
* Event chance and spacing.
* The 16-25 minute playthrough target has not been measured by a human.

## Kept but unreachable

The personal planner (`planner/`), the Rehearsal project (`main/`) and their
tests remain in the repo so earlier work and data stay intact; no screen,
shortcut, badge or place action reaches them. Their old UI screens were
deleted from the interface.

## Manual playtest checklist (Guo Hao and Brian)

1. Fresh browser profile: Activities -> Create a student -> Plan the semester.
2. Estimates: adjust one; read the clue and typical range.
3. Timetable: add a block, try an overlap, try a block past 24:00 (refused), use
   *Weekly*, remove a block, use *Quick plan*.
4. Review and lock: the lock warning is clear; nothing is editable afterwards
   (Schedule shows a read-only view).
5. Press Start repeatedly: 09:00-11:00 style classes finish in one press; the
   clock and the campus light change in about a second.
6. Overrun a task: the choice screen appears before extra time is spent.
7. Reload mid-decision: the same decision returns, no double charge.
8. Reach day 7 and day 14: the reviews open; compare estimates with needs.
9. Results -> Plan next semester: a new editable plan with last time's hints.
10. Esc opens the pause menu: Help, reduced motion, tips. Keys 1-5 switch tabs.
11. Small and large browser windows; keyboard only; mouse only.
