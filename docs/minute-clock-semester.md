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
   1. *Estimates*: one per task, in 15-minute steps, with a clue, the
      times five invented students needed and (in a later semester) last time's estimate and what it needed.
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
* **Work limits**: one press also stops when the player's own estimate is used
  up and the task is unfinished, and after 3 unbroken hours (break, push on at a
  stress cost, or stop). Tiredness is described under *Stress and speed*.
* **Unplanned work** (outside the timetable) is allowed, totalled and reported.
* **Ending the day** lists unfinished commitments before any event can fire.
* **Menus, reading, exploring** cost no time. There is no travel model: starting
  an activity places the student at its building, so walking is never required.
* **Overrun**: before spending time past a slot, the run stops and offers: stop,
  use contingency, use free time, give up a named eligible activity, or keep
  going in unplanned time. Every answer authorises exactly one stretch: the run
  stops at its end and asks again (back-to-back contingency or free blocks count
  as one stretch). Work only flows on, unasked, through the task's own slots.
  When the estimate runs out at the same boundary, one question covers both.
  Contingency that directly follows a non-final session is offered; any other
  planned partial session just ends. Fixed obligations are protected.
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

## Stress and speed

`story/sim.lua`. Stress runs from 0 to 10 and changes once, at the end of a day:

* A day's fixed commitments and study above 4 hours add 0.6 for each hour, at most 2.5.
* A late night adds 1, and there is no overnight recovery.
* An ordinary night takes 0.5 off, down to 2; after a day with under 2 hours of load
  it takes 1 off. Recreation and time with people lower it during the day.
* After three busy days in a row with no rest, each further one adds 0.5.
* A rest day is one with recreation, a break taken after some work, or at least an hour of
  reserved free time really left free. A break before any work changes nothing.

`pace` is 100% unless the student has worked 3 hours without a break, worked 6 hours
today, or has stress above 6.5. Each takes 15% off, and never more than two count. The
minutes lost are recorded apart (`exec.lost`), so a tired student's estimate is judged by
the effort the work needed. A student who plans normal days never meets any of this.

`room` is the time to spare: free hours before each deadline, less the estimated work left.
Events are judged by it, so the sensible answer to the same event can differ from week to week.
A step towards what the student hopes for counts for more. Events seen last semester come up less often.

Work that turns up after the plan was locked is counted apart (`extra_work`), not as study outside the plan.

## Later semesters

`story/content.lua` `fixed_for` and `EXTRAS`: from the second semester one more small
assignment is due, and lectures, weekday shifts and weekend shifts can be at other times.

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
* When the next semester starts, `story_history` keeps the finished one whole
  (original timetable, records, results) for the latest six; older ones keep a
  summary, to stay inside the save size limit.
* Settings gain `tips_off` and `tips_seen`.

## Provisional tuning (not validated by playtesting)

* Effort spreads per task (`story/content.lua` `COURSEWORK`), e.g. essay
  1.0 to 1.7 times the typical hour.
* Score weights (`story/evaluate.lua`): estimation .25, completion .25, planning
  coverage .10, following the plan .10, contingency .10, sustainability .10,
  commitments .05, surprises .05. A measure with nothing to assess (for
  example following an empty plan) has no score and is left out. Sustainable
  workload is multiplied by the share of the semester's coursework done.
  Contingency is judged from the plan alone, never from luck: for each task, half
  the distance from the estimate (or the middle of what others needed, if that is
  higher) to the most anybody needed, at least one hour in all. Only usable
  contingency counts: a block on or before the due day of work that already had
  time scheduled earlier. Above 2x that amount the score eases down to 40% at 7x,
  unless real overruns or disruption used it. With no study planned, work done outside the timetable scores
  "following the plan" 0 (contingency and free time used count as followed, up to the
  size of a sensible reserve).
* `python tests/run_strategies.py 1000` plays 32 strategies over the same seeds and
  profiles (`--csv FILE` keeps every semester); `python tests/run_balance.py 1 100` is
  the smaller, older comparison; `tests/balance_test.lua` checks the intended ordering on a few seeds.
* Break point (3 h), long day (6 h), the stress steps and the 15% loss of speed.
* Event chance and spacing.
* The 16-25 minute playthrough target has not been measured by a human.

## Kept but unreachable

The personal planner (`planner/`), the Rehearsal project (`main/`) and their
tests remain in the repo so earlier work and data stay intact; no screen,
shortcut, badge or place action reaches them. Their old UI screens were
deleted from the interface.

## Manual playtest checklist (Guo Hao and Brian)

1. Fresh browser profile: Activities -> Create a student -> Plan the semester.
2. Estimates: adjust one; read the clue and the five students' times.
3. Timetable: add a block, try an overlap, try a block past 24:00 (refused), use
   *Weekly*, remove a block, use *Quick plan*.
4. Review and lock: the lock warning is clear; nothing is editable afterwards
   (Schedule shows a read-only view).
5. Press Start repeatedly: 09:00-11:00 style classes finish in one press; the
   clock and the campus light change in about a second.
6. Overrun a task: the choice screen appears before extra time is spent.
   Work three hours unbroken: a break is offered.
7. Reload mid-decision: the same decision returns, no double charge.
8. Reach day 7 and day 14: the reviews open; compare estimates with needs.
9. Results -> Plan next semester: a new editable plan with last time's hints.
10. Esc opens the pause menu: Help, reduced motion, tips. Keys 1-5 switch tabs.
11. Small and large browser windows; keyboard only; mouse only.
