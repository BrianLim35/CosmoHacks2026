> **Superseded.** The game now plans and runs one semester on a minute clock; see [minute-clock-semester.md](minute-clock-semester.md). This page describes the earlier hour-based design and is kept for history.

# Story mode (fictional student life)

Story mode is a made-up student's semester (compressed into 14 fictional days), planned in advance and then locked. See `docs/locked-semester.md`. It is labelled **STORY
(FICTIONAL)** in purple wherever it appears, is saved in its own `story`
section, and never reads or changes the player's real tasks (blue, **YOUR
REAL PLAN**). Code: `story/` (pure Lua, tested in `tests/story_test.lua`),
screens `ui/screens/story*.lua`, place actions `campus/story_activities.lua`.

## Loop

1. Create a fictional student: first name plus broad circumstances (course
   load, part-time job, commute, family duties, what they hope for). No health,
   identity or other sensitive details are asked for.
2. Each fictional day has a number of usable hours. Spend them on coursework,
   recovery, or choices from events. Job shifts take their hours first.
3. From day 2, campus residents bring events. The resident waves and the
   building sign shows "! story"; walk there (or click) to hear it and decide.
4. End the day: deadlines are checked, stress changes, conditions count down,
   and the next event may arrive. After 14 days a summary and one lesson.

## Events depend on the profile

| Event | Resident / place | Only when |
| --- | --- | --- |
| Extra shift | Jordan, Campus Cafe | has a job |
| Family needs a hand | Sam, Dorm | has family duties |
| Train delay (unavoidable) | Dr Rahman, Lecture Hall | long commute |
| Deadline moved earlier (unavoidable) | Dr Rahman, Lecture Hall | standard or heavy load |
| Noisy neighbour | Sam, Dorm | lives on campus |
| Internship closing soon | Mr Okafor, Career Centre | not focused only on grades |
| Hackathon invitation, Birthday dinner | Priya, Student Centre | anyone |
| Twisted ankle (unavoidable) | Coach Lee, Recreation Centre | anyone |

Choices include accepting, declining, shortening, negotiating and replanning.
For unavoidable events only the replanning is a choice. The clinic visit after
the twisted ankle is part of every option: medical care is never presented as
something to skip for productivity.

## Durations: how this differs from the rehearsal

The original semester rehearsal (`main/sim.lua`, unchanged) applies surprise
deductions **cumulatively** by the partner's design. Story mode instead states
how long each effect lasts:

* **Today only**: e.g. train delay, birthday dinner.
* **Temporary**: a set number of days, then it ends by itself (extra shift,
  school pickups, tiredness after a late night).
* **Persistent**: lasts until the player resolves it at a place (noisy
  neighbour, sorted at the Dorm).

## Stress (fictional, 0-10)

Bands: Calm (up to 3.5), Stretched (up to 6.5), Overloaded. It rises with a
missed deadline (+1.5), bunched deadlines (+1), late nights (+1) and long
days without rest; it falls with breaks (-1), exercise at the Recreation
Centre (-2), calling someone at the Dorm (-1), social time and spare time when
nothing is pressing. Overloaded costs an hour of focus a day. On the campus the
student figure slumps and walks more slowly as stress rises.

This is a game mechanic for a fictional character. It does not measure,
diagnose or predict anyone's real stress or mental health.

## Rewards

Story insight comes from finishing fictional work on time, sensible
replanning and resolving problems. Staying up late is never rewarded. Story
insight is separate from real progress and never adds real XP.
