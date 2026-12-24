# How it was built, and how to explain it

For Guo Hao and Brian: enough to answer a judge's questions in your own words. Open the files named here and read them once before the deadline. If an answer below does not make sense to you yet, that is the part to read first.

## In one minute

The game is made in **Defold**, a free game engine, and written in **Lua**. It runs in a web browser. There is no server, no account and no outside service: everything happens on the player's computer and is saved in the browser.

It has two halves that hardly know about each other:

1. **The simulation** (`story/`) knows the rules: time, tasks, stress, events, scores. It has no graphics and could run without the engine.
2. **The presentation** (`campus/`, `ui/`) shows it: the campus, the rooms, the panels. It asks the simulation what is true and tells it what the player chose.

## What happens when you press "Attend lecture"

1. The button calls `story_start_action` in `campus/campus.gui_script`.
2. That asks the simulation, `story/sim.lua`, to run. The simulation jumps from one interesting moment to the next (a class ends, a surprise is due, planned time runs out). It does not count every second, which is why hours pass at once.
3. It stops when the player is needed and says why.
4. The game is saved, and only then does the short scene play. If you close the browser during the scene, nothing is lost.

## Decisions a judge may ask about

| Question | Answer |
|---|---|
| Why Defold? | Small web builds that start quickly, good support for the browser, free. |
| Why keep the rules apart from the graphics? | They can be tested in seconds without opening the game, and thousands of semesters can be simulated. |
| Where do the buildings, people and rooms come from? | From code. `campus/geometry.lua` makes boxes, discs and rounded shapes; `campus/rooms.lua` and `campus/figures.lua` put them together. No downloaded models. |
| How does unfinished work carry over? | `sim.todo` compares the hours booked so far with the hours done, task by task. The difference is carried over. The locked timetable is never changed, so the review can compare honestly. |
| How is the true length of a task decided? | It is drawn at random around a typical value when the semester starts, and kept hidden. The five example students come from the same spread, so their times are fair evidence. |
| Is it random? Could two people get the same semester? | It uses a seed, a starting number. The same seed and the same choices always give the same semester. That is what makes tests and fair comparisons possible. |
| How does the score work? | Eight parts, such as guessing well, keeping to the plan and useful contingency, in `story/evaluate.lua`. The results page shows what each part cost. |
| How do you know the score is fair? | We let many kinds of simulated student play the same semesters (`tests/run_strategies.py`): careful ones, optimists, ones who say yes to everything, and ones who try to cheat. Good planning should win, and tricks should not. |
| What if the save is damaged? | Each save carries a checksum, a number worked out from its contents. If it does not match, the game goes back to the last good copy. |
| Can it be played without a mouse? | Yes. Everything works from the keyboard, and panel text is also given to screen readers. |

## Honest limits

- Balance was tuned on simulated students, not real ones.
- It was tested in Chrome and Edge on one Windows laptop.
- The numbers for stress and tiredness are made up to teach a point. They are not medical.

## The team's part and the AI's part

AI assistants wrote much of the code and the tests under your direction. Say so plainly; the draft disclosure is in the [submission checklist](submission-checklist.md). What was yours: the idea, the decision that players play as themselves, the student-life direction, the carried-over work, and which experiments to keep or reject.
