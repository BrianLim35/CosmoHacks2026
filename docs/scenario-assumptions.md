# Surprise scenario assumptions

This feature rehearses time pressure. It is **not a forecast** and uses no personal history or external AI service. All events, hour ranges, and event frequencies below are fictional values that the player should check against their own calendar.

## Fixed example weeks

The opening chapter uses the player's estimated flexible hours after classes, required study, sleep, travel, care, and existing work. The Midterms example reserves five more hours than that opening week. The late semester example reserves seven more hours than the opening week. Those are illustrative changes, not sourced averages. A weekly commitment remains active in later chapters; a one-time action uses hours in its chosen chapter only.

## Optional extra events

| Event | Extra hours | When it can appear |
| --- | ---: | --- |
| Shift runs late | 2–5 | When the player chooses the campus shift or enables shift changes |
| Deadline pileup | 2–6 | Any playthrough |
| Travel disruption | 1–3 | Any playthrough |
| Unexpected errand | 2–4 | Any playthrough |
| Group task follow-up | 1–4 | Any playthrough; it can represent required coursework |

The player can edit the drawn event's hours within its range, replace it with a different event, or use only the fixed example week. An applied event can be reopened and revised from the map. It subtracts extra hours from the current chapter, stopping at zero. If the plan then exceeds the available hours, the player must revise commitments or estimates before advancing. The game never says the disruption was caused by the player.

## Sampling method

The stress test draws 100 fictional weeks from a deterministic local generator. A chosen frequency determines whether a week has one extra event: Fixed only 0%, Occasional 25%, Some change 50%, Frequent 75%. These percentages are **simulation settings**, not estimated chances of real events. Enabling shift changes or deadline pileup gives that event three times the selection weight of an ordinary event; it does not change the event's hour range. The result reports how many sampled weeks leave fewer hours than the current commitments require, plus the range of hours left. It never presents that share as a validated personal probability.

The seed and settings make repeated samples reproducible. The stress test samples from the chapter's fixed example hours, even if an extra event has been applied in the playable week. An applied event is one separate scenario. A useful real-world next step is to confirm actual dates and durations, protect a buffer where possible, and revise optional commitments if the calendar gets crowded.

The values need student playtesting and calibration before any predictive claim. Personal forecasting would require consented planned-versus-actual data, privacy review, and evaluation on held-out cases.
