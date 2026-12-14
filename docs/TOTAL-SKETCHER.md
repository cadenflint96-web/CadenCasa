# How TOTAL's iPhone sketcher works

Tested by hand on 2026-12-12 in Caden's practice file ("Claude Test") through iPhone Mirroring. This is the
reference for copying TOTAL's drawing into CadenCasa. Part 1 was replaced by the approved list in
`AIVRE-SKETCHER.md`. Part 2 is how TOTAL behaves. Part 3 is what was not tested.

## Part 1: keep, change or skip

**Replaced 2026-12-12** by the combined TOTAL and Aivre list in `AIVRE-SKETCHER.md` Part 1, which Caden approved the same day.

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
| 17 | Close against a wall that is already there: a garage or porch needs three sides, not four | Add | |
| 18 | A box floating inside an upper floor is offered as "Open to Below" and subtracted | Add; Caden confirms it on the area page like any other | |
| 19 | Your own text anywhere on the sketch | Add | |
| 20 | Symbols at real size (garage doors, fixtures, stairs, cars) | Later | |
| 21 | Free-Form Line: lines that never count as area | Later | |
| 22 | Details form behind each room label (floor, walls, trim, condition, photos) | Skip | |
| 23 | Freehand notepad | Skip | |

The mockup already does two things better: other floors show faintly while you draw (TOTAL's new page is blank), and
labels have favourites and numbers.

### Do not copy

- **Cancelled-move bug.** Swipe 4 right, then 4 left, before enter: the wall correctly disappears, but TOTAL keeps
  counting from the old spot. The next 4 left and 3 left ended 1' to the *right* of the corner instead of 7' left.
- **Leftover number.** Pressing enter to switch to Cursor leaves the typed number in the box, so the next
  number is added to its end (10 became 1010).
- **Back does not cancel.** The back arrow on the area name page keeps the change.
- **Doubled labels.** Where two areas share a wall, both lengths print on top of each other.
- **Area counted twice.** A non-living box that touches the house walls is taken out of the house. One that floats
  inside is **not**, and nothing warns you. See "Cutting an area out of the house". The mockup always takes it out;
  the real app flags the overlap but does not take it out yet.
- **House label that ignores the opening.** With a 20 sq ft Open to Below, the sketch still said "Second Floor 500"
  while the totals said 480.
- **Name and type that disagree.** An area can be named "Non-Calculated" and still be counted as non-living.
- **Symbols that resize when you move them.** On a thin symbol, such as a garage door, the resize handles cover it.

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
- **Every swipe moves the end of the waiting wall from where it is now** (tested again 2026-12-12). It goes to the next
  spot that way that lines up with a corner, so up, right, down walks around the sketch. The start of the wall stays put.
- That is why a sideways swipe bends a wall onto a corner that is off the line. Box example (R 10, D 10, L 9, up, left):
  10.1', 84°, legs 10' and 1'. Enter closes it at 95 sq ft.
- In Place Cursor, a swipe with no number does nothing.

### Dots while drawing (checked through iPhone Mirroring, 2026-12-13)
Drawn: 10' up; one wall 5' across and 10' down; a no-number swipe up plus 5' right (one angled wall); 3' down; 2' right.
- Pale red dots show only at the **next lined-up spot in each straight direction**, counted from the end of the line.
  With the end at (10, 7) and corners at x = 0, 5 and 10, the dots were (5, 7) and (10, 0). Not (0, 7) as well.
- When the next stop that way is a real corner, nothing pale shows beyond it.
- While a wall is waiting, the dots are counted from its end, not from the last corner.
- While an angled wall is waiting, its two leg corners show as dots, with grey brackets giving the legs.
- No dot where a line would cross a slanted wall. No slanted dots: a diagonal swipe with no number does nothing.
- Nothing offers to repeat the last angled wall.
- The angle (a red arc with a number, the turn from straight on) shows only while the wall waits. After enter it is gone.
- The way back is the grey shading and the two numbers at the top right. No line, no length.
- Legs add up until enter: a second swipe before enter bends the waiting wall into one angled wall.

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
  - Areas that touch move and rotate with it. Areas that stand apart do not. (Tried both ways 2026-12-12: moving the house
    brought its touching patio along; moving the garage left the house where it was.)
  - Copy asks for the whole area or just the outline, then says to long-press where it should go.
- **Tap a label:** only the label is selected, and it can be turned.

### Area math
TOTAL uses exact positions, not the rounded labels. Check: 10' right, 10' at 30°, 10' at 60°, 23.7' left, 13.7' down
shows 254.9. The exact figure by hand is 254.90.

### Cutting an area out of the house
Tested on a 30' × 20' house (600 sq ft). All figures match the hand math.

| Drawn inside the house | What TOTAL did | House | Total living |
|---|---|---|---|
| 10' × 10' garage in a corner | Closed by itself when the third side met the house wall. Offered as Non-Living | Label drops to 500 | 500 |
| 5' × 4' box, touching nothing | Offered "Open to Below", Subtract From Living, without being asked | Label stays 500 | 480 (its own −20 line) |
| 4' × 3' box, touching nothing, set to Non-Living | Not taken out. Its 12 sq ft is counted as living **and** non-living | Label stays 500 | 480 (should be 468) |

- The first side ran along the house wall. TOTAL then split that wall's label in two (10' and 10').
- For CadenCasa's own test of this: 600 − 100 − 20 − 12 = **468**.

**The garage becomes its own space** (tested 2026-12-12 on a 35' × 50' house with a 20' × 20' corner missing, 1,450 sq ft):
- One 20' line from the inside corner to the right wall is enough. Enter splits the house at once and opens the name page
  for the garage.
- House 35' × 30' = 1,050. Garage 20' × 20' = 400. The 50' wall is now 30' on the house and 20' on the garage.
- The house keeps a corner where the garage starts, so its bottom wall reads 15' and 20'. The shared wall shows 20' on
  both sides. Selecting either area highlights only its own shape.
- Deleting the garage leaves the house at 1,050. The garage's space does not come back.

### Totals page ("..." menu, Info)
- Switches between Current Page and All Pages. Living and non-living are listed apart, one line per area, with the
  page number. Checks: 254.9 + 500 = 754.9, and 95 + 80 + 100 = 275.
- Room count comes from the labels: Rooms, Bedrooms, Baths. A bath is not counted as a room.

### Labels
- A list sorted by name or in your own order, with add, edit and a Stamp switch. The list opens at the top every time.
- **Stamp off:** pick a name, tap once, and the label lands exactly there, selected. One label per trip.
- **Stamp on:** every tap drops another copy until enter. No numbering (three labels all say "Bedroom"). Stamp turns
  itself off each time the list opens.
- Move a label by dragging, or by number plus arrow. It does not snap. It can be copied and turned.
- Each label holds a room record: photos, name, "counts as a room", floor, walls, ceiling, trim, condition.
- Deleting a label warns that the room's details go with it and that this can't be undone.
- **Text Label ("..." menu):** type anything, then tap to place it. It prints in blue, and every further tap drops
  another copy until enter.

### Symbols
- Groups: Favorites, Appliances, Autos, Bathroom, Doors, Fireplaces, Furniture, Kitchen, Landscaping, Office, Other,
  Patio, Pools, Staircases, Windows. Each has a favourite star, and there is a Stamp switch.
- They arrive at real size (a double garage door is 16' × 1.08'). Type a new width or height; it resizes from the
  centre. They turn in 45° steps. They do not attach to walls.

### Pages
- A plain list with Edit and +. A new page opens at once, blank, with the cursor in the middle. Nothing from the other
  page shows through.
- The first area on page 2 was named "Second Floor" by itself, because page 1 already had a First Floor.

### Free-Form Line and Draw
- **Free-Form Line** draws with the same keypad, arrows and dots, but leaves a thin line with no length. Closing it
  makes no area and opens no name page.
- **Draw ("..." menu)** is a separate freehand notepad with its own pages. It is not part of the sketch.

## Part 3: not tested

- **Trace.** It asks for an a la mode login ("to enable TOTAL Sketch Pro features"), so it was left alone. Help says it
  follows existing walls from one corner to another.
- Pasting a copy, pinch zoom and dragging the bow ruler. These gestures do not come through the mirroring.
- The rest of the label list. Lists do not scroll through the mirroring.
- ScanToSketch, which needs the phone's camera.
