# How TOTAL's iPhone sketcher works

Tested by hand on 2026-12-12 in Caden's practice file ("Claude Test") through iPhone Mirroring. This is the
reference for copying TOTAL's drawing into CadenCasa. Part 1 is what Caden still has to choose. Part 2 is how
TOTAL behaves. Part 3 is what was not tested.

Nothing in "Suggestion" is decided until it is copied into `SKETCH-DESIGN.md` under a date.

## Part 1: keep, change or skip

Mockup = the clickable iPhone mockup linked in `SKETCH-DESIGN.md`.

### Where TOTAL and the mockup differ

| # | What | TOTAL | Mockup today | Suggestion | Caden |
|---|---|---|---|---|---|
| 1 | Second number and swipe before enter | Moves add up. 10 down then 9 left is one angled wall (13.5', with both legs shown) | The new digits are added to the waiting wall's length | Copy TOTAL. With a number, a sideways swipe adds a leg. With no number, it snaps to a corner | |
| 2 | Arrows in Place Cursor | Nudge about 0.1 ft. A number plus an arrow moves exactly that far | Jump to the next corner. Typing a number starts drawing | Keep the jump, add number plus arrow for an exact move, and start drawing with enter | |
| 3 | Angle key | Asks for the turn away from the last wall (default 30°), then you touch one of two directions on a picture | Compass numbers: 0 right, 90 up, 180 left, 270 down | Copy TOTAL: it is the turn you measure on site | |
| 4 | Walls that skip enter | Tapping a dot, or a direction on the angle page, draws the wall at once | Every wall waits for enter | Keep enter on every wall, as Caden asked in the first mockup feedback | |
| 5 | Rounding of wall labels | 10.0499' shows as 10.1' (it looks rounded twice) | Shows 10' | Keep the mockup: round once | |
| 6 | Area shown | Two decimals, trailing zeros dropped (251.75, 254.9, 95) | One decimal | Keep one decimal (round 2 decision, pending ANSI-VERIFY #9) | |

### In TOTAL, not in the mockup yet

| # | What | Suggestion | Caden |
|---|---|---|---|
| 7 | Tap a red dot to run a wall to it | Add | |
| 8 | Blue dot after an angled wall: repeats the same turn and length (bays, octagons) | Add | |
| 9 | Move a whole wall: tap it, then number plus arrow. The shape stays closed and the neighbours stretch | Add | |
| 10 | Move a whole area by dragging (snaps to other areas) or by number plus arrow | Add | |
| 11 | Areas that touch move and rotate together | Add | |
| 12 | Copy just the outline of an area (useful for a second floor) | Add with copy and rotate | |
| 13 | Enter with nothing waiting switches between Draw and Cursor | Add | |
| 14 | Double-tap empty space to fit everything on screen | Add with pinch zoom | |
| 15 | Curved (bowed) walls | Later; rare | |
| 16 | Photos on an area | Skip | |

### Do not copy

- **Cancelled-move bug.** Swipe 4 right, then 4 left, before enter: the wall correctly disappears, but TOTAL keeps
  counting from the old spot. The next 4 left and 3 left ended 1' to the *right* of the corner instead of 7' left.
- **Leftover number.** Pressing enter to switch to Cursor leaves the typed number in the box, so the next
  number is added to its end (10 became 1010).
- **Back does not cancel.** The back arrow on the area name page keeps the change.
- **Doubled labels.** Where two areas share a wall, both lengths print on top of each other.

## Part 2: how it behaves

### Tools and keypad
- One dropdown for the tool: Area Line, Free-Form Line, Modify, Place Cursor, Trace.
- Keypad: `1-5 enter [box]` over `6-0 . del ang undo redo`.
- The arrow pad appears in Area Line only after a number is typed. In Modify it shows when something is selected.
  In Place Cursor it is always there.
- A swipe does the same as an arrow while drawing.

### Drawing a wall
1. Type a number, then swipe or tap an arrow. The wall shows in colour and the number box clears.
2. Enter makes it solid black. Undo before enter removes the whole waiting wall in one press.

While a shape is open:
- The top right shows how far it is back to the start (for example `10' ↑  1' ←`), counted from the end of the
  waiting wall.
- Grey fill runs back to the start. Green rings mark the two open ends.
- Red dots mark spots that line up with corners, including corners of other areas.
- A red square marks a right angle. An angled wall shows its angle and both legs.

### Swiping or tapping an arrow with no number
- Goes to the first spot that way that lines up with a corner. The same swipe again goes to the next one.
- A sideways swipe then bends the waiting wall onto a corner that is off the line. Box example (R 10, D 10, L 9,
  up, left): 10.1', 84°, legs 10' and 1'. Enter closes it at 95 sq ft. This is the rule Caden described.
- In Place Cursor, a swipe with no number does nothing.

### Angles
- Type the length, press `ang`, type the turn, touch a direction. FLIP swaps the angle for the one that makes
  180° with it (30° and 150°).
- Check: 10' right, then 10' at 30° up. TOTAL shows 18.7' and 5' back to the start. By hand: 10 + 10·cos 30° = 18.66,
  10·sin 30° = 5.

### Closing
- Enter closes the shape when the waiting wall ends on the start.
- Enter also closes when a new area has come back to a wall it shares with another area (8' patio on a 10' porch
  wall: 80 sq ft, without drawing the shared wall).
- Enter with a gap still open does **not** close it, even when the gap is one straight run. It switches to Place
  Cursor and leaves the shape open. Enter again carries on from the same end.
- After closing, the name page opens. After Ok the tool is Place Cursor, ready for the next area.
- Undo after Ok takes two presses: the first only selects the area, the second reopens it at its last wall.

### Naming an area
- One long name list for everything, grouped (Common Areas, Carports, Decks and Patios, Garages, Porches). Names can
  be added and removed.
- Picking a name sets the type by itself (Closed Porch set Non-Living). Types: Living, Non-Living, Subtract From
  Living, No-Calc.
- TOTAL guesses the first name: First Floor for the first shape, and again later while no First Floor existed;
  Concrete Patio for the one attached to the porch.
- Each area belongs to a structure: Property > Dwelling > areas, with buttons to add a structure or an area.
- Double-tapping an area's label opens its details: photos, name, level number, type, below grade, attic access,
  wall height, ceiling under 7 feet, total area, finished area.

CadenCasa already differs here by decision: Aivre's UAD 3.6 choices instead of this list (round 2).

### Place Cursor
- Tap to place. Near a corner it snaps to it; anywhere else it stays where you tapped.
- An arrow alone nudges about 0.1 ft. A number plus an arrow moves exactly that far.
- Enter starts drawing from there. On an open end it carries on that shape.

### Modify
- **Tap a wall:** label on/off, angle, and length with ◀ ▶ (0.1 ft steps, from Caden's 15:32 recording). Walls are
  easy to hit; tapping a corner also picks a wall. No way to drag a corner was found.
  - Number, then enter, sets the length. On a closed shape this **reopens** it and shows the gap. The mockup already
    does this, so that open question is answered.
  - Number, then arrow, moves the whole wall at once with no enter. 2' down turned 8' × 10' (80 sq ft) into
    8' × 12' (96 sq ft). The porch next to it did not change.
- **Tap a wall's blue middle dot:** a yellow ruler that **bows** the wall, 0.1' per tap. Check: a 0.2' bow in a 23.66'
  wall took 254.90 down to 251.75. By hand, ⅔ × 23.66 × 0.2 = 3.15.
- **Tap inside an area:** it turns yellow, with Copy, Define (reopens the name page), Area Labels, Line Labels, Info
  and rotate (45° steps).
  - Dragging snaps left-right and up-down separately to other areas' corners and walls.
  - Areas that touch move and rotate with it. Areas that stand apart do not.
  - Copy asks for the whole area or just the outline, then says to long-press where it should go.
- **Tap a label:** only the label is selected, and it can be turned.

### Area math
TOTAL uses exact positions, not the rounded labels. Check: 10' right, 10' at 30°, 10' at 60°, 23.7' left, 13.7' down
shows 254.9. The exact figure by hand is 254.90.

### Labels
A list sorted by name or in your own order, with add, edit and a Stamp switch.

## Part 3: not tested

- Free-Form Line and Trace (Help says Trace follows existing walls from one corner to another).
- Placing labels, the rest of the label list, and the Stamp switch.
- Symbols, pages, Text Label and Draw.
- Pasting a copy, pinch zoom and dragging the bow ruler. These gestures do not come through the mirroring.
- Cutting a garage out of the house. It is known only from Caden's recordings and screenshots.
- ScanToSketch, which needs the phone's camera.
