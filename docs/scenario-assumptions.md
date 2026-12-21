# Surprise scenario assumptions

This feature rehearses time pressure. It is **not a forecast** and uses no personal history or external AI service. All events and hour ranges below are fictional values that the player should check against their own calendar.

## Starting estimate

The player sets estimated flexible hours after classes, required study, sleep, travel, care, and existing work. This is the initial baseline. Midterms and late semester do not make an additional fixed deduction. Each generated surprise subtracts from the hours left after earlier surprises, stopping at zero. The game carries the reduced availability into the next chapter; it does not reset to the initial estimate. These are illustrative scenario costs, not sourced averages or a claim that disruptions last all semester. A weekly commitment remains active in later chapters; a one-time action uses hours in its chosen chapter only.

## Automatically generated extra events

| Event | Extra hours | When it can appear |
| --- | ---: | --- |
| Shift runs late | 1–3 | When the player chooses the campus job |
| Deadline pileup | 2–4 | Any playthrough |
| Travel delay | 1–2 | Any playthrough |
| Unexpected errand | 1–2 | Any playthrough |
| Group task follow-up | 1–2 | Any playthrough; it can represent required coursework |

Midterms and late semester each draw and apply one eligible event automatically. The same event type is not drawn twice in one playthrough. The event subtracts hours from the current available amount, stopping at zero. The player sees the original estimate, hours entering this chapter, event cost, and resulting hours, then can revise commitments or estimates on the map if the plan is overloaded. There is no event selection, replacement, or dismissal control. The game never says the disruption was caused by the player.

## Sampling method

The stress test draws one eligible event for each of 100 fictional weeks using a local pseudorandom generator. Eligible event types have equal selection weight; the shift event is eligible only when a campus job was chosen. An event's hours are drawn uniformly from its listed inclusive range. The result reports how many sampled weeks leave fewer hours than the current commitments require, plus the range of hours left. It never presents that share as a validated personal probability.

The game derives an internal seed from the system clock and playthrough count. Repeating the stress test within one playthrough gives the same results; a new playthrough can give different events and samples. The stress test samples one alternative event from the hours entering the current chapter, before that chapter's applied surprise. Earlier surprises remain reflected in that starting amount. A useful real-world next step is to confirm actual dates and durations, protect a buffer where possible, and revise optional commitments if the calendar gets crowded.

The values need student playtesting and calibration before any predictive claim. Personal forecasting would require consented planned-versus-actual data, privacy review, and evaluation on held-out cases.
