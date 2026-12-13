# How Aivre's iPhone sketcher works, and the best of both

Tested by hand on 2026-12-12 in a practice report Caden chose, through iPhone Mirroring. Everything drawn was
deleted afterwards. TOTAL's side is in `TOTAL-SKETCHER.md`. Part 1 is the combined list; Caden
approved all 20 items on 2026-12-12. Part 2 is how Aivre behaves. Part 3 is what was not tested.

The decisions are written up in `SKETCH-DESIGN.md`, "Round 3".

## Part 1: the best of both

This replaces the "Suggestion" columns in `TOTAL-SKETCHER.md` Part 1. Its numbers there are in brackets.

| # | What | TOTAL | Aivre | Pick | Caden |
|---|---|---|---|---|---|
| 1 | Angled wall from two taped legs (1) | 10 down, 9 left, enter: one 13.5' wall | Same | Add | Yes |
| 2 | Angle key (3) | Asks for the turn from the last wall | No typed angle found, only 45° arrows | TOTAL | Yes |
| 3 | Tap a red dot to run a wall to it (7) | Yes, draws at once | Nothing happens | TOTAL, but it waits for enter | Yes |
| 4 | Dot that repeats the last angled wall (8) | Yes | No | TOTAL | Yes |
| 5 | What shows while drawing | Clean: feet left to the start, right-angle mark | Dotted line back to the start with its length, every corner angle | TOTAL's clean screen plus Aivre's dotted line. Angles only when not square | Yes |
| 6 | Number plus arrow moves the cursor exactly (2) | Yes | Yes | Add | Yes |
| 7 | Enter with nothing waiting switches Draw and Cursor (13) | Yes | The centre button confirms the start point and goes to Draw | Add | Yes |
| 8 | Garage or porch uses walls already there (17) | Yes | Yes. A corner garage took two walls | Add | Yes |
| 9 | Types after closing | One long name list | UAD 3.6 lists, unanswered boxes outlined in red | Aivre, with its full lists | Yes |
| 10 | Open to Below (18) | Offers it by itself for a box inside an upper floor | Under Misc | Both: in the list, and offered by itself upstairs. Caden confirms | Yes |
| 11 | Area with no type yet | Not seen | Left out of the totals with no warning | Neither: mark it, and say so on the totals | Yes |
| 12 | Area drawn inside the house | Missed a box that touched no wall | Always cut out | Aivre, plus a flag when an area is only partly inside | Yes |
| 13 | Totals | Living and non-living apart | "Total Above Grade" includes garage and porch. Small picture of each shape | TOTAL's split, with Aivre's small pictures | Yes |
| 14 | Move a whole wall (9) | Number plus arrow | Drag, snaps to a whole foot | Both. Drag only works on a wall already selected | Yes |
| 15 | Move an area (10, 11) | Touching areas come along | Areas inside come along, a touching porch stays behind | TOTAL | Yes |
| 16 | Copy, rotate, flip (12) | Copy, outline copy, 45° rotate | Copy, duplicate, rotate, flip. Flipping turned a label upside down | All of them, labels stay upright | Yes |
| 17 | Hide one measurement | Switch in Modify. Shared walls print on top of each other | Tap the measurement, tap Hide | Aivre, and measurements never overlap | Yes |
| 18 | Your own text (19) | Separate tool | Type it in the label search box | Aivre | Yes |
| 19 | Zoom (14) | Double-tap to fit | + and − buttons. Re-centres after each wall, so a 30' house runs off the screen | Keep the mockup's auto-fit, add pinch and double-tap | Yes |
| 20 | Feet and inches (12'6") | Not seen | A switch under More > Display | Skip, unless Caden tapes in inches | Yes, skip |

**Staying as they are in the mockup:** enter on every wall (4); an arrow with no number goes to the next corner and the
opposite arrow steps back (both apps agree on the first, Aivre on the second); rounding once (5); one decimal for areas
(6); changing a wall's length opens the gap (TOTAL does the same, Aivre quietly leans the next wall); one-tap Close only
on a straight run; name and square feet on every area; other floors showing faintly; favourites and numbered labels; no
grid.

**Later:** curved walls (15), symbols (20), free lines (21). **Skip:** photos (16), room forms (22), notepad (23), lasso,
label folders.

### Do not copy from Aivre
- **Typed numbers that drift.** A garage typed as 10 × 10 showed 9.9' on two sides, and the house read 501 and 601
  instead of 500 and 600. A typed length must stay exactly as typed.
- **"Total Above Grade" is not GLA.** It added the garage and the porch.
- **Area with no type vanishes** from the totals without a word.
- **Leaning wall.** Changing 30' to 32' moved one corner, leaned the next wall to 84.3° and gave no warning.
- **Undo and Redo share a spot.** When there is nothing left to undo, the button becomes Redo, so one tap too many
  puts the mistake back.
- **Lost start point.** Placing a start point and then tapping Draw threw the point away.
- **Square feet disappear** once an area has a type.
- **Upside-down labels** after a flip, and a delete button hidden behind the zoom control.

## Part 2: how it behaves

### Drawing
- Nothing draws until a start point exists: Origin, tap (snaps to a near corner), centre button.
- Number, arrow, centre button. Before the centre button, more numbers and arrows add legs (30 right and 20 up = 36.1').
  Typing always adds to the waiting wall (11 waiting, then 30 right = 41). Delete only edits the number.
- Arrow with no number goes to the next spot in line with a corner, counting corners of other areas. Pressing again goes
  to the next one; the opposite arrow steps back. It can step past your own start: the start was at 13.5' and the porch's
  corner at 14.0', which left the closing wall at 87.7°.
- With no corner ahead it goes to the whole-foot grid, which can leave a stray 0.5' wall.
- While a typed wall waits, an arrow along it nudges 1 foot, and an arrow across it adds a leg as long as the last one.
- Diagonal arrows are 45°, with the length along the slant. Check: right 10, 5 up-right, up 8, left 13.5, close.
  Aivre shows 150 sq ft. By hand: 13.54 × 11.54 − 3.54² ÷ 2 = 149.96.

### Closing
- Auto Close is offered by the pen after two walls, even when the gap is a long diagonal (only straight gaps were closed
  with it here).
- A shape closes by itself when the last wall lands on an existing wall: the 10 × 10 corner garage (two walls) and the
  12 × 8 porch (three walls).

### Types (UAD 3.6)
- **Above Grade:** Unit, Level 1–10, Finished / Unfinished / Finished (Nonstandard).
- **Below Grade:** Unit, Level B1–B5, the same three types.
- **Porch/Patio:** Balcony, Deck, Gazebo, Stoop, Open Porch, Open Patio, Covered Porch, Covered Patio, Screened Porch,
  Screened Patio, Enclosed Porch, Enclosed Patio, 3 Season Room, Patio, Porch, Portico.
- **Garage/Carport:** Garage, Carport.
- **Outbuilding:** ADU/Garage, Barn, Boathouse, Bunkhouse, Enclosed Kennel, Greenhouse, Guest House, Indoor Riding Arena,
  Manufactured Home, Office, Pool House, Shed, Silo, Stable, Standalone ADU, Studio, Workshop, Other (Describe).
- **Misc:** Storage, Open to Below, Non Calculated Area, Undefined Area, Inground Pool.
- Confirm stays dim until every red box is answered. Closing the window leaves the area without a type.
- Tapping an area's label offers Edit (reopens the window with the current answers) and Hide.

### Area math
All on a 30' × 20' house. Aivre reads up to 1 sq ft high because of the drift above.

| Drawn | House by hand | Aivre's house | "Total Above Grade" |
|---|---|---|---|
| 10 × 10 garage in a corner | 500 | 501 | 601 |
| Plus a 12 × 8 porch lying over the house | 404 | 405 | 601 |
| The same porch changed to Open to Below | 404 | 405 | 505 |

### Editing (Select)
- Tap a wall: it turns red, shows its corner angles, a delete button and the keypad. Number plus arrow does nothing.
- Drag a selected wall: the shape stays square and closed (20' became 24').
- A slow drag from inside an area moves it. A quick one is ignored.
- Select All puts one box around everything, with flip, rotate, stretch, copy, duplicate and delete. Flip and delete were
  tried.

### The rest
- **Labels:** search or create, favourites, folders. Pick one, tap to place, with delete and resize on the label.
- **Features:** doors, stairs, fireplaces, outdoor symbols.
- **More:** Canvases (named pages), Display (straight lines only, grid, feet and inches, restore hidden measurements),
  Calculations, Exhibits, Actions.
- Saves by itself while you draw.

## Part 3: not tested
- Pinch zoom and long-press. These gestures do not come through the mirroring.
- Copy and paste, rotate, stretch handles, lasso, pressing Hide, a second canvas, and placing a symbol.
- Exhibits, which belongs to the report rather than the sketch.
