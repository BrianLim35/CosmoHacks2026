# Art direction and visual notes

How the game looks and why, for anyone changing it. Everything is made in code: there are no images, models or paid assets.

## The look

A warm, tidy, low-poly campus on a small island, in the style of a paper model. Five rules keep it together:

1. **Every place is recognisable without its label.** Each has its own wall material, colour, outline and one landmark.
2. **Colour means something.** Purple is the story and the main button, amber is "here" or "selected", red is trouble, green is done. Buildings stay softer than the interface.
3. **Detail near, calm far.** Brick, stone, tiles, paving and mown grass are drawn from the position in the shader and fade out with distance, so nothing shimmers.
4. **Light tells the time.** Shadows follow the sun; at dusk windows light up one after another, and lamps throw a soft pool.
5. **The student is the only one with a ring.** Other people carry no label or marker, so nobody mistakes them for something to click.

| Place | Material | Landmark |
|---|---|---|
| Dorm | red-brown brick, dormers | bicycles by the door |
| Library | pale stone, columns and pediment | an open book |
| Lecture Hall | brick with stone trim, clock and cupola | the arched entrance |
| Student Centre | glass walls | a roof garden with solar panels |
| Career Centre | tall, stepped back | a rising arrow |
| Campus Cafe | dark boards, striped awning | a giant cup on the roof, lit terrace |
| Recreation Centre | banded dome | the marked pitch with nets |

## People

`campus/crowd.lua` decides who is where; `campus/crowd.script` draws them. Seven students walk between doors, keep to the right and give way; others sit, read, talk or drink. There are fewer early, late and at weekends. They have no collision, so they cannot block the player, and nothing in the semester depends on them. With reduced motion the walkers are left out and the rest hold still.

Poses are built once per look and direction and then reused. That is why more people cost less than the eight residents did before.

## Panels

- The panel is as tall as its content, so the campus stays in view. A full panel still ends above the bar.
- Pictures (`ui/charts.lua`, `ui/calendar.lua`) always come with a sentence that says the main thing in words.
- A pressed button darkens for a moment. Finished work is met with a little falling paper, except with reduced motion.
- `tests/screens_test.lua` builds every panel through several semesters and fails if text is cut, covers a control or runs off the panel.

## Budget

Tests allow 110,000 vertices for the campus and 1,560 for a person. A frame at the start draws about 110,000 vertices in 68 calls.

## Measured

Headless Chrome, one Windows laptop with Intel graphics, same inputs. "Before" is batch 4.7.

| | Before | Now |
|---|---|---|
| 1280x720, standing | 147 fps, slowest 5% of frames 18 ms | 165 fps, 6 ms |
| 1280x720, walking | 156 fps | 164 fps |
| Processor slowed four times, walking | 46-50 fps | 63 fps |
| No graphics card (software drawing) | 57 fps | 53 fps |
| First drawn frame | 0.7-0.8 s | 0.8-1.1 s |

These are one machine's numbers. A weak laptop has not been tried by anybody.

## Known limits

- The camera moves to keep the student in view. When it cannot, a round opening is cut in the roof or tree that hides them (`campus.fp`, `see_through`).
- The campus is one level: people do not climb stairs or enter buildings.
