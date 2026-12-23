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
- **Compare** puts the planned and lived timetable side by side, and marks each guess on the task's usual range.
- Lessons say what happened, why, and what to do. A sound guess that met bad luck is called that. A repeated mistake is called a repeat.
- **Since last time** compares two semesters: guessing, deadlines, plan kept, stress, unplanned work and contingency.
- When planning, the hint gives the usual range and its middle. It never fills anything in.

Scoring weights did not change, and returning gives no bonus.

## The controlled comparison

`tests/learning.lua` gives the same student the same second semester (same seed, work and events) twice: once repeating the old habit, once following the advice. The table is the mean score over 200 seeds.

| First-semester habit | Keeps to the plan: repeats | Keeps to the plan: follows advice | Only presses Follow: repeats | Only presses Follow: follows advice |
|---|---|---|---|---|
| Keeps the first figures | 88.3 | 91.1 | 75.1 | 88.4 |
| Guesses 30% low | 77.4 | 91.1 | 58.5 | 88.4 |
| Guesses 50% high | 85.1 | 91.1 | 84.2 | 88.4 |
| No contingency | 85.0 | 91.1 | 68.2 | 88.4 |
| Low, and no contingency | 75.6 | 91.1 | 48.6 | 88.4 |

- Total estimate error falls from about 40% to 16% for a low guesser.
- For a student who only follows the plan, missed deadlines fall from 3.2 a semester to 0.8 (low guesser).
- Copying last semester's figures also helps, and in one case it beats the advice: low guessers who only press Follow score 91.4 by copying, against 88.4. The old advice also made them reserve about nine hours, which protects someone who never works outside the plan.

A test in `tests/balance_test.lua` keeps this true in later versions.

## What it does not show

- That a person would read the advice, understand it or follow it. The simulated student obeys it perfectly.
- That anything carries over to real planning. Only people can show that: see the [playtest guide](playtest-guide.md).
