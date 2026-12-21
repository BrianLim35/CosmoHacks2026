# The Opportunity Atlas: remaining iterations

Current baseline: a locally tested Defold/HTML5 prototype with three chapters, 12 opportunities, editable hour estimates, changing time limits, and a two-page debrief. Each numbered iteration should finish in its own descriptive commit and leave the game runnable.

## 1. Usability and accessibility

- Implemented: visible keyboard focus, clearer hour and effort labels, locked-place explanations, larger supporting text, and priority selection feedback.
- Defold compile and HTML5 bundle pass. The opening screen and focus movement were checked at a 1280×720 browser viewport.
- Still to verify with a person using the game: a complete keyboard and mouse playthrough, smaller desktop windows, and whether a new player understands the plan without guidance. Treat this iteration as in progress until those checks pass.
- A complete mouse and keyboard playthrough was verified during iteration 2. Text and layout still need review at smaller desktop sizes with an intended user.
- **Done when:** a new player can finish and explain the plan without developer guidance.

## 2. Small 3D atlas in Defold — implemented

- Implemented: a procedural Defold mesh with raised destinations, animated height changes, and prerequisite routes that draw open when a source is chosen. The mesh shares state with the GUI, and the text cards remain available through mouse and keyboard.
- Checked in an HTML5 build: choosing Extra study blocks turns its destination teal and draws a route to Study group; advancing to Midterms raises the newly available destinations.
- The map uses an orthographic 3D mesh with different elevations and text status for locked, open, and chosen destinations. It remains a compact semester map, with original procedural geometry rather than external art.
- An end-to-end browser playthrough reached both plan pages. Keyboard focus moved to a card action, Enter selected it, and the final review reflected that choice. A public hosted build and independent playtest remain later tasks.
- The later visual pass added campus building fronts and windows, swaying trees, a walking student, a waving peer at selected places, readable signs above locations, and left-aligned detail text. This remains a stylized isometric scene; visual playtesting is still needed.

## 3. Surprise scenario stress test — implemented and revised

- Each playthrough gets an internal random seed. No sensitive details are entered or stored for surprises.
- Midterms and late semester automatically draw and apply an eligible extra event. The player sees its cost and responds by revising commitments on the map; the event cannot be chosen or dismissed.
- A local 100-week stress test draws one eligible event per sample, reports sampled overload count and remaining-hour range, states its assumptions, and offers a recovery action. It explicitly says the sample is not a real-world probability.
- The event library and sampling rules are documented in [scenario assumptions](scenario-assumptions.md). A user playtest and calibration are still needed before any predictive claim.

### Optional later AI layer

An AI service may phrase an event or suggest a realistic recovery option using only approved event types and bounds. Validate its structured output before using it. Keep any secret key on a server, never in the Defold HTML5 client. A genuinely personalized forecast requires consented planned-versus-actual history, calibration, and playtesting; do not claim one from the first scenario generator.

## 4. Real-life planning and student playtest — in progress

- Implemented: a seven-day, three-window weekly check. Players mark windows blocked by fixed class, work, or care duties and place chosen activities; conflicts and still-unplaced hours are reported. These three-hour windows are planning placeholders, not an exact calendar.
- Implemented: a two-page in-game plan with commitments, time-window status, surprise reductions, priority review, tradeoffs, and next action.
- Prepared a [five-student playtest guide](playtest-guide.md) with an optional anonymous Formaloo question set. Recruitment, actual responses, and a mechanic change based on observation are still pending.
- **Done when:** about five intended users complete the playtest, their observed misunderstandings are recorded, and the game is revised from that evidence.

## 5. Polish and local build

- A scene-led campus UI with an introductory hero, bright procedural world, compact planning cards, chapter HUD, and surprise overlay has been implemented. Improve visuals and sound further without obscuring costs, choices, or explanations.
- Added three original short interface cues and a mute key.
- Bundled an optimized HTML5 release locally in ignored `dist/wasm-web/TheOpportunityAtlas/`. A local browser playthrough covered both automatic surprise weeks and the final plan.
- The player requested no app hosting. Keep build output local.
- Consider Momen only if an optional companion adds value beyond the in-game plan. Consider GradBuddy only if verified API documentation supports a relevant feature; no sponsor eligibility is claimed until it works.
- **Done when:** the local build is playable and all external tools/assets are documented.

## 6. Submission

- Push the source and commit history to a public GitHub repository.
- Prepare the Devpost description, AI-use disclosure, research/playtest notes, and a two-to-three-minute demo video that states the team's actual division at the start.
- Submit before January 18, 2027 at 4:00 PM CST (January 19 at 6:00 AM Singapore time). Verify the current official rules before submission.

The surprise feature is implemented locally in Defold without an external AI API. A real predictive model remains a later research task with data and validation requirements.
