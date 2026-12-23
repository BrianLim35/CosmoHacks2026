> **Superseded.** The game now plans and runs one semester on a minute clock; see [minute-clock-semester.md](minute-clock-semester.md). This page describes the earlier hour-based design and is kept for history.

# Locked semester plan (story mode)

The point of the semester simulation is to practise planning a whole semester
in advance. So the plan is made first and then **locked** until the semester is
over. This applies to story mode (the fictional semester). The real-world
productivity planner (`planner/`) and the original rehearsal (`main/`) are
unchanged.

## Before the semester: planning

`story/plan.lua` holds an editable draft: for each piece of coursework the
player's **estimate**, the hours allocated on each of the 14 days, plus
**contingency** hours and reserved **free time** per day. Fixed commitments
(cafe shifts) are already in the timetable and cannot be moved. Three steps in
the UI: estimate, schedule, then a plain warning that confirming locks the plan.
Warnings (over-full days, unscheduled estimate hours, no contingency) never
block the plan; making a tight plan is part of learning.

How long work really takes is hidden: real effort is the typical hours times a
seeded factor of 0.8 to 1.6, so estimates are tested. A "similar work" range is
shown while estimating.

## Locking

`sim.confirm_plan` freezes the draft into `state.baseline` (a deep copy plus a
checksum) and removes the draft. Every `plan_*` function then refuses with
"the timetable is locked". Nothing in the game writes to the baseline.

## During the semester: execution

Everything that happens is recorded in `state.exec` and the execution tasks,
separate from the baseline.

* **Working** longer than a task's slot is allowed. Extra hours are paid from
  that day's contingency, then free time, otherwise they displace other planned
  work (`exec.displaced`).
* **Finishing early** frees the later slots (`exec.freed`); it is neither a miss
  nor a reschedule.
* **Missing** a slot records the missed hours (`exec.missed`). The work stays
  open and the timetable does not rearrange itself.
* **Events** change execution only: lost hours, extra unplanned work, and
  effective deadlines (`task.due`; the original stays in `task.base_due`).
  Event wording was changed so no option implies rearranging the timetable.
* **Weekly reviews** (days 7 and 14) summarise the week. They cannot unlock edits.

## Evaluation

`story/evaluate.lua` scores the original plan: estimation accuracy (and
over/under tendency), schedule adherence, important responsibilities, deadline
management, contingency use, sustainable workload and handling surprises.
Fairness rules:

* hours lost to **unavoidable** events are forgiven in adherence up to the
  amount of shortfall;
* a deadline an unavoidable event moved earlier counts as met when the work is
  finished by the original date;
* the player's **response** to an event is scored separately (`exec.events[].quality`)
  from its cost.

## Saving

Story format version 2. A save with a baseline always loads as locked (or
finished), even if the file says "planning"; a baseline that fails its checksum
makes the story unreadable instead of editable; a version 1 story is reset with
a note. `sim.next_semester` creates a fresh planning state with last semester's
estimates and lessons as hints, leaving the finished record intact.
