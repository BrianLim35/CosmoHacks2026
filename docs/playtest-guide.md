# Playtest guide

How to watch someone play and learn from it. It is a plan, not a record: **nobody has been tested with it yet.** The first round is Guo Hao, Brian, and three to five students.

Taking part is voluntary, and a player may stop at any time. Everything in the game is made up, so nobody needs to talk about their real timetable. Use a letter for each player (P1, P2...). Do not write down names, contact details, health, money or real schedules. For anyone under 18, follow your school's rules on permission first.

## Before the session (5 minutes)

1. Build and open the game: `bash scripts/build_html5.sh`, then `python scripts/package_web.py`, then `python scripts/package_web.py serve`, and open the address it prints. Keep to one build for the whole round, and note the line in `version.txt` (inside the ZIP).
2. Open a **new private window for each player**, so nobody inherits a save.
3. Check that the sound is on and the window is at least 1280 pixels wide.

## What to say

Read this out, and nothing more:

> This is a game about living through a semester that you plan yourself. You play as yourself; make up any detail you like. I am testing the game, not you. Please think out loud: tell me what you are looking at and what you expect to happen. I will not be able to help, because I want to see where the game is unclear. You can stop whenever you like.

If they ask how something works, say "What would you try?" If they are stuck for a full minute, give the smallest hint you can and **write it down as a hint**. Do not say that the game is about estimating, or what contingency is for: that is what you are testing.

## While they play (20-30 minutes)

Write the minute, what they did, and their own words. Tick what happens without a hint.

| Watch for | P__ |
|---|---|
| Finds how to begin (minutes: ___) | |
| Takes the practice semester, or skips it | |
| Changes at least one estimate from the first figure, and says why | |
| Uses the chart of five other students | |
| Adds or moves contingency on purpose | |
| Reads the warnings before locking | |
| Understands the first "time used up" question before answering | |
| Tells an invitation from a disruption | |
| Finds Follow the plan, and reads what it reports | |
| Does something on campus by choice | |
| Reads "Work on first" in the results, and says whether it fits what happened | |
| Opens Compare or Lessons | |
| Starts a second semester without being asked | |
| Books by hand (by clicking the picture, or with buttons), or presses Quick plan | |
| Presses Follow again after it warns about a deadline, or works on it | |
| Notices when something they hope for is open on campus | |
| Doubts a number, or finds two that disagree (which?) | |
| Walks to a building and does something there, or always presses Start in the panel | |
| Watches the scenes, or skips them (from which one on?) | |
| Notices **carried over** on the To do card, and does something about it | |
| Looks at the time budget before locking, and changes something because of it | |

Also note every place where they sigh, misread, press the wrong thing, or press without reading.

## Questions afterwards (5 minutes)

Ask these before showing or explaining anything.

**Did it teach?**

1. In your own words, what was the game about?
2. Why did you get that score? What cost you the most?
3. What is contingency time for? When does it not help?
4. Five students needed 5, 5 and a half, 6, 7 and 8 hours for an essay. Your last one took 8. What would you guess for the next one, and why? *(Listen for "about the middle, 6" or a reason that uses all five; "8, because it took 8" is the mistake the game tries to correct.)*
5. What would you do differently in a second semester?
6. When you planned, how much time did you think you had? Was that right?
7. Was there a moment when you had taken on too much? How did you notice?
8. When two deadlines competed, how did you choose?
9. What did "carried over" mean? What did you do about it?

**Was it any good?** From 1 (not at all) to 5 (very):

| | 1-5 |
|---|---|
| I knew what to do next | |
| The decisions felt like real choices | |
| The score felt fair | |
| I enjoyed it | |
| I would play another semester | |

10. Did it feel like living a semester, or like filling in a timetable?
11. What was the most confusing moment?
12. What would you remove?

## Comparing a first and second semester

Ask players who have time to play again, **without telling them what to change**. From Performance, copy for each semester:

| | Semester 1 | Semester 2 |
|---|---|---|
| Score | | |
| Estimates off by (%) | | |
| Deadlines missed | | |
| Study outside the plan | | |
| Contingency reserved and used | | |
| "Work on first" says | | |

After a second semester, **Performance > Lessons > Your planning so far** shows most of this side by side.

How to read it:

- Look at what the player **changed in the plan** first (guesses, contingency, spread) and the score last. The two semesters have different work and luck: in simulation, the same student's score can move by ten points for no reason of their own.
- Compare the "Work on first" advice from semester 1 with their semester 2 plan. Did they act on it? Did they mean to?
- Someone who improves may just have learned the buttons. Question 4 above is the better sign of understanding.
- Three to five people can show what is confusing. They cannot show that the game improves planning, so do not say so in the submission.

## Writing up a problem

One per problem, in the repository's issues or a shared note:

```
Title:      what went wrong, in one line
Player:     P2, first semester, day 4
Build:      the line in version.txt
Browser:    Chrome 143, Windows 11, 1366 x 768
Did:        what they pressed, in order
Expected:   in their words if possible
Happened:   what the game did (add a picture)
Hint given: yes / no
How bad:    stopped them / slowed them / annoyed them
Seen by:    how many players so far
```

After the round, fix what stopped anyone and what two or more people tripped on. Change as little as possible, then test again.
