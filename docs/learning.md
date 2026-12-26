# Does the feedback teach anything?

What the results screen teaches, how it was tested, and what the test cannot show. **Everything here is simulated.** No person has been measured.

## The question

In batch 4.6 a scripted returning student scored 81.4 in both semesters. Either the advice was poor, or the test could not have shown an improvement.

## What was wrong

1. **The advice was wrong for people who guess low.** It counted the same shortfall twice: "guess more" and "reserve more on top". A student who guessed 30% low was told to reserve about nine hours, for almost no gain.
2. **It pointed at the last figure, not the usual range.** Effort varies every semester. Copying what a task took last time chases luck; the middle of the usual range is the better guess.
3. **It did not say what a mistake cost**, so nothing showed which lesson mattered.
4. **The test was weak.** The script already planned well, so at most three points were available, and it compared two single semesters with different work and different luck.

## What changed

- Each score shows the points it lost, and the results name what to work on first.
- **Compare** puts the planned and lived timetable side by side, and marks each guess on what others needed.
- Lessons say what happened, why, and what to do. A sound guess that met bad luck is called that. A repeated mistake is called a repeat.
- **Your planning so far** puts up to three semesters of the same student side by side: guessing, deadlines, plan kept, stress, unplanned work and contingency. A sentence names a habit, such as guessing too low twice in a row. Scores are not called better or worse, because no two semesters ask the same.
- **Open tasks** show what priorities need: when a task is due, the hours to go by your own guess, the hours booked for it, and whether it counts double. They never show the real effort, and the order is yours to decide.
- When planning, the player first guesses each part of the work alone. Only then are five invented students' times drawn as bars, with the guess across them. It never fills anything in. Over 3,000 simulated semesters the middle of the five was as good a guess as the middle of the exact range (off by 14.3% and 14.4%), so nothing is lost by not stating a range nobody could know.
- The results also say what was put right since last time.

Returning gives no bonus.

## The controlled comparison

`tests/learning.lua` gives the same student the same second semester (same seed, work and events) twice: once repeating the old habit, once following the advice. The table is the mean score over 200 seeds.

| First-semester habit | Keeps to the plan: repeats | Keeps to the plan: follows advice | Only presses Follow: repeats | Only presses Follow: follows advice |
|---|---|---|---|---|
| Keeps the first figures | 90.2 | 95.7 | 77.7 | 92.7 |
| Guesses 30% low | 73.6 | 95.6 | 50.5 | 92.7 |
| Guesses 50% high | 91.2 | 95.7 | 90.0 | 92.4 |
| No contingency | 82.2 | 95.7 | 63.1 | 92.7 |
| Low, and no contingency | 65.7 | 95.6 | 41.1 | 92.7 |

- Total estimate error falls from about 42% to 14% for a low guesser.
- For a student who only follows the plan, missed deadlines fall from 4.8 a semester to 1.1 (low guesser).
- Copying last semester's figures also helps, but less than the advice for every habit (85 to 92). It is off by 18% on average, because effort changes every semester.

A test in `tests/balance_test.lua` keeps this true in later versions.

## What it does not show

- That a person would read the advice, understand it or follow it. The simulated student obeys it perfectly.
- That anything carries over to real planning. Only people can show that: see the [playtest guide](playtest-guide.md).
