# Sketch and app UI design (brief §12, in progress)

Working notes for the UI/sketch design. Decisions get copied into PROJECT_BRIEF.md §12 once settled.
Nothing here is decided until it is under **Decisions** with a date.

**How TOTAL and Aivre behave, tested by hand:** see `TOTAL-SKETCHER.md` and `AIVRE-SKETCHER.md`. The second one has the
combined list Caden still has to approve. Where they disagree with the notes from recordings below, they win.

## Reference material received

### 1. Keypad sketcher on iPhone (believed to be a la mode TOTAL Sketch), recording 2026-12-12 15:06
Observed workflow (no narration):
- Plain white canvas, no grid. Top toolbar of icons; two-row number pad pinned at the bottom
  (`1-5 enter [value]` / `6-0 . del ang undo redo`); a floating 4-way arrow pad on the canvas.
- Draws a perimeter side by side: arrow for direction, number for length, enter. Angled sides via `ang`
  (45° here, 2.8' runs).
- While drawing, a grey fill previews the shape closing back to the start point.
- Top-right readout shows the offset from the current point back to the start (e.g. `50' ↓ 20' →`), so you
  can see what is left to close.
- Snap/alignment hints: red dots where the pen lines up with earlier corners; a red square marks a right angle.
- Every side gets its dimension label as it is drawn.
- On closing: a Properties sheet. "Current Assignment" (Dwelling), "Current Area Name" (First Floor), long
  grouped name lists (Common Areas: Addition, Attic, Basement, Casita, Exterior Utility, First Floor,
  Non-Calculated…; patios: Covd Patio, Deck, Enclosed Patio, Open Patio, Pergola, Ramada, Screened Patio,
  Wood Deck, Horse Stalls, Tack Room…; Garages: 1–6 Car Attached / Built-in / Detached). Bottom tabs:
  Living Area / Non-Living Area / Subtract From Living / No-Calc Area.
- Area label at the centre: name + square feet to 2 decimals ("First Floor 1854.11 Sq ft").
- Garage drawn **inside** the house outline; living area dropped by the garage's 400 sq ft automatically
  (1854.11 → 1454.11).
- Selected area highlights yellow. Selection toolbar: Copy, Define, Area Labels on/off, Line Labels on/off,
  Info, rotate (45° steps).
- Room labels from a long list (sort by name/custom, "Stamp" toggle), placed as plain text inside the outline
  (Bedroom, Bath, Kitchen) with a drag handle.

### 2. Aivre's built-in sketcher on iPhone, recording 2026-12-12 15:08
Observed workflow (no narration):
- Light, modern look. Grid background with rulers on top and left, origin axes, zoom % with +/- and a
  floating Undo button. Header: Aivre logo, "Return to Report", delete, Save/Saved.
- Bottom tab bar: Origin, Draw, Select, Labels, Features, More.
- Draw keypad: 3×4 number pad plus an 8-way arrow pad (includes diagonals for 45° sides) with a centre button.
  "Length" readout; a small angle control showing the turn (e.g. `+90° 0.0'`).
- Corner angles drawn as arcs with degrees at every vertex while drawing (90°, 135°, 103.1°…).
- Live dimension on every side; ruler highlights the current run (e.g. `25.0'` badge on the ruler).
- "Auto Close" button floats near the shape while the outline is open; grey fill previews the closed shape.
- On closing: a classification dialog that matches ANSI/UAD 3.6 — Scope (Above Grade, Below Grade,
  Porch/Patio, Garage/Carport, Outbuilding, Misc), Unit (Unit 1 / Building 1), Level (1–10), Type (Finished,
  Unfinished, Finished (Nonstandard)). Garage scope asks Garage vs Carport.
- Area label at the centre is the classification, not the size ("L1 - Above Grade Finished Area").
- Garage drawn as its own shape sharing a wall with the house.
- Labels panel: search or create a label, All / Favorites, custom folders, chips with stars (Bedroom,
  Bath – Full, Bath – Half, Kitchen, Living Room…). Placed labels are small boxed red text you can drag,
  resize or delete.

### 3. TOTAL Sketch screenshots: garage cut out of the exterior (2026-12-12 15:21)
- Exterior drawn first as one outline ("First Floor 1854.11 Sq ft").
- Garage then drawn inside it ("2 Car Built-in 400 Sq ft"). TOTAL splits it off: the First Floor becomes the
  L-shape that is left (1454.11 Sq ft) and the garage is its own area. Selecting either highlights only its own
  part in yellow.
- The shared walls are dimensioned on both sides (20' above and below the garage's top wall, 12' both sides).
- Toolbar while an area is selected: Copy, Define, Area Labels on/off, Line Labels on/off, Info, rotate by 45°.

## Open questions
Tracked in the conversation rounds; answers recorded below.

## Decisions

### Round 1 (2026-12-12)
- **Model the sketcher on TOTAL Sketch, not Aivre.** TOTAL's drawing is "pretty flawless"; keep its simplicity.
- **Drawing input:** TOTAL-style number pad plus arrow pad. Also **swipe** on the canvas to set direction
  (left, right, up, down and diagonals). Type the length, press enter.
- **Workflow on site:** measure a side, enter it, measure the next, enter it, around the whole exterior. Then
  measure the garage and cut it out of the exterior.
- **Garage cut-out (like TOTAL):** draw the garage inside the exterior outline; the app splits it into its own
  area and takes it out of the living area. (Today the model flags overlaps; this needs a deliberate "cut out"
  rule, and the area table must show the subtraction.)
- **Lift the pen:** you can stop drawing, move the cursor to another point and carry on in the same sketch.
  Moving the cursor must not start a new area (Aivre's behaviour, disliked).
- **Snap points always visible** while drawing (TOTAL), with Aivre-style smart snapping.
- **Odd angles:** rare; measured on site as an angle, entered with an angle key.
- **Not closing:** when the taped sides don't close, show the gap and let him fix it (no automatic closing
  of a mistake). Auto-close is wanted only when the last side is a clean straight run back to the start
  (as in Aivre). *Interpretation, to confirm.*
- **Room labels:** placed inside the outline. Done Aivre-style: finish the sketch, then attach labels from a
  panel of chips/favourites. Not TOTAL's long list you scroll back through for every label. Pinch-zoom must
  never drop a label (Aivre bug).
- **Zoom** must be smooth and predictable (Aivre's felt odd).
- **Room shapes/measurements:** not needed on the sketch; exterior outline plus labels is enough.
- **Drawing screen look:** plain background like TOTAL (no grid). Each area shows its name and square feet.
- **Current CadenCasa look:** look and layout both need redoing ("unpolished").

### Round 1 follow-ups (2026-12-12)
- **Auto-close** confirmed: one-tap close only when the last side is a single straight run back to the start;
  otherwise show the gap.
- **Swipe** confirmed with a twist: **type the length first, then swipe** the direction (the swipe draws the
  side). The arrow pad does the same thing.
- **Garage/house shared wall:** taped to the **garage side** of the wall. Check against ANSI (ANSI-VERIFY #12).

### Round 2 (2026-12-12)
- **Classifying an area after closing:** like Aivre's UAD 3.6 dialog (screenshot 2026-12-12 15:30): Scope
  (Above Grade, Below Grade, Porch/Patio, Garage/Carport, Outbuilding, Misc), Unit, Level 1–10, Type (Finished,
  Unfinished, Finished (Nonstandard)). Garage/Carport asks Garage or Carport. Porch/Patio and the other scopes
  need their full UAD 3.6 sub-lists (screenshots still wanted).
- **Second floor and other levels:** each is a fresh sketch on its own layer (TOTAL "layer").
- **Casitas and detached structures:** on the same page as the house.
- **Outdoor areas:** sketched every time: porches, patios, decks, balconies, everything on the UAD 3.6 list.
- **Fixing a wrong side (TOTAL, recording 2026-12-12 15:32):** tool menu → Modify → tap the side. It turns
  teal and a bar appears: Label on/off, angle (e.g. 270) with rotate buttons, length with ◀ ▶ that step
  0.1 ft (31 → 30.7 → 30.4 → 30.2 → 30). The far end of that side moves; nothing else changes. Then Place
  Cursor at the end point and keep drawing. Tapping the side's midpoint shows a yellow ruler with ◀ 0' ▶ that
  bows the side into a curve (corrected 2026-12-12 after testing; it does not slide the side). The tool menu also has Area Line, Free-Form Line and Trace. He likes how this works.
- **Copy and rotate:** both used.
- **LiDAR scan:** wanted for complex interiors, townhomes/condos/apartments, upstairs areas: anything measured
  from the inside.
- **Mac:** full sketching and editing, plus export.
- **Area figures:** one decimal ("per ANSI"). Check against the standard (ANSI-VERIFY #9); today's code shows
  0.1 sq ft per line and whole sq ft totals.
- **Room labels:** numbered (Bedroom 2), and the app counts bedrooms and baths.
- **Job list:** address, date, total GLA.
- **Look:** light mode only.

## Mockup 1 (2026-12-12)
Clickable iPhone mockup (private to Caden): https://claude.ai/artifact/PCziSggmMoSc2gKWGGnqCD
Covers: job list, TOTAL-style pad and arrows, swipe, gap readout and straight-run Close, UAD-style
classification sheet, garage cut-out, Modify (0.1 ft steps or type a length), Cursor, Labels panel with
favourites and numbering, layers, area totals, undo/redo.

Choices made in the mockup that Caden has not decided yet:
- Modify on a closed outline: the sides after the edited one keep their lengths, so the outline opens and
  the gap shows (his "show me the gap" rule). TOTAL does the same (tested 2026-12-12).
- Angles use compass numbers: 0 right, 90 up, 180 left, 270 down. Type the length, press ang, type the angle, enter.
  TOTAL's own ang key asks for the turn from the last wall instead (tested 2026-12-12). Caden to choose.
- Cursor snaps to corners and to the two ends of an open outline; anywhere else rounds to 0.5 ft.
- Bedrooms and baths are always numbered; other rooms only when there are two or more.
- Areas outside GLA are tinted light grey on the drawing screen (not a PDF decision).
- The drawing zooms itself to fit; no pinch zoom yet.
- Not in the mockup: copy and rotate, Open to Below, LiDAR scan, the Mac layout, the PDF page, the Unit field, levels 5–10.

### Mockup 1 feedback (2026-12-12, comment on the mockup)
- **Every side is length → swipe (or arrow) → enter.** Swiping only shows a preview; enter confirms it.
- **Arrow with no number jumps to the next snap point** in that direction; tap again for the next one.
  Mockup choices still to confirm: snap points are spots lining up with corners (no wall midpoints); the
  opposite arrow steps back; enter no longer repeats the last direction.

### Mockup 1 feedback, round 2 (2026-12-12, TOTAL video of cursor and off-axis snapping)
What the video shows TOTAL doing: in Place Cursor the cursor jumps from corner to corner. (Corrected 2026-12-12:
those were taps near corners. TOTAL's arrows only nudge the cursor, or move it a typed distance. Jumping with the
arrows is the mockup's own idea.)
Back in Area Line, tapping down from one end of an open outline first gives a straight side (right-angle
mark), then the next tap jumps to the outline's start, which sits 1 ft off that line. The side becomes
angled, with the angle (85°) and both legs (12' and 1') shown. Enter closes the outline.

Caden wants both, plus:
- **A simple dropdown for the mode** (Draw / Modify / Cursor / Labels) instead of the tab bar.
- **The keypad numbers line up and are all one size.** 1–5 sit over 6–0, enter spans two keys and the
  length box spans three, like TOTAL.

Mockup choices still to confirm:
- ~~Off-axis corners as extra stops on the same arrow~~: replaced, see below.
- The angle shown is measured from level (0–90°), whole degrees, like TOTAL's 85°.
- In Cursor mode, an arrow jumps to the nearest corner within 45° of that direction. Tapping puts the
  cursor on a corner (or the nearest half foot). "Draw from here", enter, or just typing a length starts
  drawing.
- An open outline is never lost. If the cursor sits on one of its ends, drawing carries it on. Starting
  anywhere else leaves it open (with green end rings) until the cursor goes back to an end.
- The dropdown sits at the top left of the drawing; the tab bar row is gone.

### Closing onto an off-line dot (Caden, 2026-12-12)
Reaching a dot that is off the line takes **a swipe toward the dot**, not another tap of the same arrow.
His example is a box: R 10, D 10, L 9. Swipe up gives a straight 10' with "1' ←" left over. Swipe left,
toward the start dot, bends the side onto the dot (angled, with the angle and legs shown). Enter closes the
shape. Tapping the same arrow again only moves through straight snap points.

Caden confirmed (2026-12-12):
- The sideways swipe reaches **any corner, at any distance** (not just within 2 ft), not only the start dot.
  The nearest corner that way comes first. Swiping the same way again steps to the next corner out.
- Swiping the other way puts the side back to straight.
- A swipe with no length typed works like the arrow pad (it snaps). With a length typed, it aims the side.

Side effect to watch: a sideways swipe on a waiting side always looks for a corner first. It turns the side
only when there is no corner that way. To re-aim a side swiped the wrong way, delete the length and start over.

## Still to get from Caden
- Finished sketch pages as they appear in a report (TOTAL, Aivre, TrueTracts) for the PDF page design.
- ~~Aivre's sub-options under Porch/Patio, Outbuilding and Misc.~~ Got them: `AIVRE-SKETCHER.md`, "Types".
- ANSI Z765-2021 text for rounding (#9) and the garage common wall (#12).
