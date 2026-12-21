# The Opportunity Atlas: remaining iterations

Current baseline: a locally tested Defold/HTML5 prototype with three chapters, 12 opportunities, editable hour estimates, changing time limits, and a two-page debrief. Each numbered iteration should finish in its own descriptive commit and leave the game runnable.

## 1. Usability and accessibility

- Implemented: visible keyboard focus, clearer hour and effort labels, locked-place explanations, larger supporting text, and priority selection feedback.
- Defold compile and HTML5 bundle pass. The opening screen and focus movement were checked at a 1280×720 browser viewport.
- Still to verify with a person using the game: a complete keyboard and mouse playthrough, smaller desktop windows, and whether a new player understands the plan without guidance. Treat this iteration as in progress until those checks pass.
- Add visible keyboard focus and test the entire mouse and keyboard flow.
- Clarify the difference between fixed commitments, flexible hours, one-time actions, weekly actions, and the qualitative effort check in the game itself.
- Check text size, contrast, and layout in a desktop browser at common window sizes.
- **Done when:** a new player can finish and explain the plan without developer guidance.

## 2. Small 3D atlas in Defold

- Replace the flat location grid with a compact, original 3D campus/semester map while keeping readable 2D cards and controls.
- Animate route openings and event changes; make locked, open, and chosen routes distinguishable without colour alone.
- Keep mouse and keyboard destination selection so precise movement is unnecessary.
- **Done when:** different decisions visibly change the 3D world and the HTML5 build remains smooth and readable.

## 3. Surprise scenario stress test

- Ask for a stability setting and optional known risks, such as variable shifts or a deadline-heavy week. Do not request sensitive personal details.
- Create a documented library of plausible disruptions with editable hour ranges. Use a seed so a playthrough can be reproduced and tested.
- Sample possible weeks locally in Lua. Show a range or share of simulated weeks where the plan exceeds available time, the assumptions behind that result, and at least one recovery action. Do not present that share as a validated real-world probability.
- Let the player dismiss, edit, or replace a generated event. Keep the fixed example events as an offline fallback.
- **Done when:** a player can see how a surprise changes their hours, revise the plan, and understand that this is scenario rehearsal rather than prediction.

### Optional later AI layer

An AI service may phrase an event or suggest a realistic recovery option using only approved event types and bounds. Validate its structured output before using it. Keep any secret key on a server, never in the Defold HTML5 client. A genuinely personalized forecast requires consented planned-versus-actual history, calibration, and playtesting; do not claim one from the first scenario generator.

## 4. Real-life planning and student playtest

- Add a simple day/time check or export so the plan can reveal overlapping commitments, not just total hours.
- Treat non-negotiable work, care, and required coursework as fixed constraints. Make the final plan editable or copyable.
- Test with about five intended users if recruitment is possible. An optional anonymous Formaloo survey can ask what priority, tradeoff, overload risk, and next action they identified.
- Record findings and change at least one mechanic based on observed confusion.
- **Done when:** the plan is actionable and the evidence shows what students understood or missed.

## 5. Polish, integrations, and public build

- Improve visuals and sound without obscuring costs, choices, or explanations.
- Bundle HTML5, host it, and verify a complete playthrough in a clean browser.
- Consider Momen only if an optional companion adds value beyond the in-game plan. Consider GradBuddy only if verified API documentation supports a relevant feature; no sponsor eligibility is claimed until it works.
- **Done when:** a judge can use the public link without setup and all external tools/assets are documented.

## 6. Submission

- Push the source and commit history to a public GitHub repository.
- Prepare the Devpost description, AI-use disclosure, research/playtest notes, and a two-to-three-minute demo video that states the team's actual division at the start.
- Submit before January 18, 2027 at 4:00 PM CST (January 19 at 6:00 AM Singapore time). Verify the current official rules before submission.

The surprise feature is **iteration 3**. It is possible in the existing Defold project without an external AI API; a real predictive model is a later research task with data and validation requirements.
