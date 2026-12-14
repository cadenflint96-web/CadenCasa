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

### Round 3: the best of TOTAL and Aivre (2026-12-12)
Caden approved all 20 items of `AIVRE-SKETCHER.md` Part 1 ("Yes, all of them"). These are decisions for the drawing
screen. They do not decide the PDF page. Numbers match that table.

Drawing
- (1) Two taped legs make one angled wall: 10 down, 9 left, enter = 13.5'.
- (2) The angle key asks for the **turn from the last wall** (starts at 30°), then one of two directions on a picture.
  Flip gives the other angle (150°). This replaces the compass angles in mockup 1.
- (3) Tapping a red dot aims a wall at it. It still waits for enter.
- (4) A blue dot repeats the last angled wall: same turn, same length. (Round 12: only after a turn gentler than a
  square corner.)
- (5) While drawing: feet left to the start, the right-angle mark, and a dotted line back to the start with its length.
  Corner angles show only when the corner is not square.
- (6) In Cursor, a number and an arrow move exactly that far. An arrow alone goes to the next corner.
- (7) Enter with nothing waiting switches between Draw and Cursor.
- (8) A garage or porch closes against walls already there (corner garage two walls, porch three).

Types, cut-outs and totals
- (9) Aivre's full UAD 3.6 lists, with unanswered boxes outlined in red (amber since Round 5).
- (10) Open to Below is in the Misc list, and is offered for a box inside an upper floor. Caden confirms it.
- (11) An area with no type is marked on the sketch and the totals page says so.
- (12) An area drawn inside the house is always cut out. One that is only partly inside is flagged. (Changed in Round 4:
  one drawn against a wall becomes its own space, and the house outline shrinks.)
- (13) Totals keep living and non-living area apart, with a small picture of each shape.

Changing things
- (14) Move a whole wall: number and arrow, or drag it once it is selected. The shape stays closed.
- (15) Move an area the same two ways. ~~Touching areas and~~ areas inside it come along. (Changed in Round 4: it moves
  alone.)
- (16) Copy, outline copy, rotate by 45°, flip. Labels always stay upright.
- (17) Tap a measurement to hide it. Measurements never print on top of each other.
- (18) Your own text: type it in the label search box.
- (19) Auto-fit stays; pinch and double-tap are added.
- (20) Feet and inches: skipped.

## Mockup 1 (2026-12-12)
Clickable iPhone mockup (private to Caden): https://claude.ai/artifact/PCziSggmMoSc2gKWGGnqCD
Covers: job list, TOTAL-style pad and arrows, swipe, gap readout and straight-run Close, UAD-style
classification sheet, garage cut-out, Modify (0.1 ft steps or type a length), Cursor, Labels panel with
favourites and numbering, layers, area totals, undo/redo.

Choices made in the mockup that Caden has not decided yet:
- ~~Modify on a closed outline opens it and shows the gap~~: approved in Round 3 ("Staying as they are").
- ~~Angles use compass numbers~~: replaced by the turn from the last wall (Round 3, item 2).
- Cursor snaps to corners and to the two ends of an open outline; anywhere else rounds to 0.5 ft.
- Bedrooms and baths are always numbered; other rooms only when there are two or more.
- Areas outside GLA are tinted light grey on the drawing screen (not a PDF decision).
- ~~The drawing zooms itself to fit; no pinch zoom yet.~~ Pinch added in mockup 2.
- Not in the mockup: LiDAR scan, the Mac layout, the PDF page.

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
- ~~The angle shown is measured from level (0–90°), whole degrees, like TOTAL's 85°.~~ In mockup 2 it is the turn from
  the last wall, the same number the angle key asks for.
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

## Mockup 2 (2026-12-12)
Same link as mockup 1. It has items 1 to 19 of Round 3. Checked by 104 hand-worked cases and by clicking through it.
Hand answers worth turning into unit tests when the real editor is built:

| Case | Answer |
|---|---|
| 30×20 house; 10×10 corner garage, 5×4 Open to Below and 4×3 storage inside | GLA 600 − 100 − 20 − 12 = **468** |
| 10 right, 10 down, 9 left, up bent onto the start | **95** sq ft |
| 10 down and 9 left as one wall | **13.5'** |
| 10 right, then 10 at a 30° turn | **18.7'** and **5'** back to the start |
| Eight 10' walls at 45° turns | **482.8** sq ft |
| 8 wide × 10 deep, with an 8' wall moved out 2' | **96** sq ft |
| 10×6 deck half over a 30×20 house | house **570**, and a flag |
| 10.1 × 9.9 | **99.99** sq ft, and the labels still read 10.1' and 9.9' |

Small choices made in mockup 2 that Caden has not confirmed:
- Only two answers are filled in ahead of time, and both still need Save: the first area on a level starts as Above
  Grade, Finished; a box inside an upper floor starts as Open to Below.
- "Later" closes the type sheet and leaves the area marked as having no type.
- ~~A box inside the house moves by itself.~~ Round 4: everything starts as "Moves alone". The button on the card switches
  to "Moves with".
- "Same spot" puts a copied floor straight above the one it came from.
- ~~Moving a house wall does not take a touching porch with it. Pushed into the porch, the overlap is flagged. Pulled
  away, the gap is not.~~ Decided: it stays and the gap is flagged (Round 4, item 5).
- Open to Below and Non Calculated Area are listed under "Cut out, not floor area".
- A name too long for a small area goes onto two lines.
- The card for a selected wall or area sits at the bottom right, beside the arrows.

### Round 4: feedback on mockup 2 (Caden, 2026-12-12, with a video)
1. **The garage becomes its own space**, as in TOTAL. The house outline gives that space up for good: its walls, its
   measurements and its yellow highlight stop at the garage. Checked in TOTAL first (`TOTAL-SKETCHER.md`, "Cutting an
   area out of the house").
2. **The first floor moves on its own**, without the garage. This is different from TOTAL on purpose: there, areas that
   touch move together.
3. **An arrow always jumps to the next dot in the direction tapped or swiped**, from where the end of the line is now.
   This replaces two older rules: the sideways swipe that bent a wall onto "any corner", and the opposite arrow
   stepping back. Its name is **dot jump** (confirmed by Caden, 2026-12-12). Use that name in notes, code and tests.
4. **45° arrows on the pad.** With a number, that length along the slant. With no number, a dot jump.
5. **Moving a house wall leaves a touching porch where it is, and warns about the gap** ("Stay, warn me").

How mockup 3 does it (same link):
- *Split.* An area drawn inside another one, against one of its walls, is taken out of that outline. One line from wall
  to wall is enough. Both areas keep a corner where they meet, so the house's bottom wall reads 15' and 20'.
- A box that touches no wall stays a hole: the house outline does not change, and the box is subtracted.
- Deleting the garage does not give the space back to the house (same as TOTAL). Undo does.
- If the cut leaves the house in two parts, both parts stay.
- *Dot jump.* A dot is any place on the way that is in line with a corner, or where a slanted line meets a slanted wall.
  Every jump lands on a dot that was already showing. Back on the starting corner, nothing is waiting.
- It stops at in-line places too, not only real corners. Going right along the top of Caden's house it stops above the
  garage corner (15') before the far corner (35').
- (Changed in Round 12.) A slanted arrow stops only at real things: a corner it runs exactly into, or a drawn wall it
  meets. Only the next dot each way shows.
- The slanted arrows are hidden while a straight wall is selected in Modify.

- *Gap warning.* Works for anything that lay against the moved wall (porch, garage, patio), whichever of the two areas
  the wall belongs to. It shows in three places: a message at once, "2' gap" in red under the area's name, and a line on
  the totals page with the width and the length of the gap.
- The gap is measured fresh each time. It goes away when the two touch again, when something is drawn in the gap, when
  one of them is deleted, or with undo. It cannot be waved away by hand.
- Moving a whole area away on purpose is not flagged.
- Not covered in the mockup: changing a wall's length opens the shape, and closing it again forgets the gap. The real
  editor should keep it.

Hand answers for unit tests (185 cases were checked in all):

| Case | Answer |
|---|---|
| 35 × 50 house less a 20 × 20 corner, then one 20' line across | 1,450 becomes house **1,050** and garage **400** |
| Its right wall | 50' becomes **30'** (house) and **20'** (garage) |
| Garage deleted | house stays **1,050** |
| Garage pushed 4' into the house | **80** sq ft flagged, house 970, never counted twice |
| 12 × 8 notch in the middle of a wall of a 30 × 20 house | outline **504**, 8 corners |
| 30 × 50 house drawn over a 30 × 10 garage across its middle | two parts of **600** |
| Video: 10' at 45° from the top left corner, then up, right, right, down, down | (7.1, 0), (15, 0), (35, 0), (35, −7.1), (35, −30) |
| ↘ from that corner with no number | **42.4'** (the bottom wall). Before Round 12 it stopped first at 21.2', in line with 15' |
| 30 × 20 house, 12 × 8 porch below it, house wall moved 2' away | house **540**, porch **96**, **2'** gap along **12'** |
| The same wall moved 2' into the porch | 24 sq ft overlap flagged, no gap |
| Then 5' back the other way | **3'** gap |
| Porch wrapping a corner, side wall moved 2' in | **2'** gap along 10', though it still touches below |

### Round 5: Order Desk's look (2026-12-12)

Caden: "Can you design the layout using the style from Order Desk?" Order Desk is his own web app (`~/order-desk`). The
style rules are in its `DESIGN.md`, the exact colors, shadows and sizes in `src/app/globals.css`. Copy from those two
files when the real app is built. Read only: nothing in that project changes for CadenCasa.

Published as mockup 4 (same link). **Waiting for Caden's reaction.** The drawing rules from Rounds 1 to 4 did not change.

Screens:
- **Jobs.** One white list with a small plan, street, city and date, GLA at the right, and an amber "1 to check" when an
  area has no type, two areas overlap, or there is a gap. "New Job" is the blue button. Search by address.
- **Job page (new).** Job list → job page → sketch. Plan picture with a level switch, areas with any warnings, then the
  details (address, order number, inspection date, notes). A job with nothing drawn shows the details first. "Export PDF"
  only says the page isn't designed yet.
- **Sketch.** Same places for the arrows, keypad and cards. Levels open as a small menu instead of a full sheet.

Style, in short:
- Inter; near-white cool page, white cards with a hairline edge, round buttons, one blue main button per view.
- Blue means selected or "do this". Amber means needs a look. Red means delete, plus the red dots. Green is the pen, the
  start, and the way back to it.

Decided (Caden, 2026-12-12, "Yes, amber"):
- Unanswered boxes in "What is this area?" are **amber**, not red. This replaces the red outline from Round 3. Order Desk
  keeps red for errors and late work.

Changed from what Caden approved earlier, told to him but not answered yet:
- A selected wall or area is **blue**, not teal or yellow.
- An area with no type and the gap note are **amber**, not red.
- The save button in that box says **Done** and stays blue. While something is missing it does nothing, and the line
  beside it says what is still needed.

Not part of this round: the PDF page, the LiDAR scan, the Mac layout (Round 6).

### Round 6: the Mac window (2026-12-12)

Caden picked "Mac layout" as the next thing to design. Published as mockup 5: same link, a second screen called
"CadenCasa (Mac)" beside the iPhone one. **Approved by Caden as designed (2026-12-12: "Yes, keep it").** Same drawing rules and the same math as the
phone; only the layout, the keyboard and the mouse are different.

Layout, modelled on Order Desk's Map page. One window, no separate pages:
- **Left:** the jobs, with a blue New Job button and a search box. Opens to 248, closes to 64 (pictures only, ⌘\).
- **Middle:** the sketch, as large as it fits. Tools top left, levels top right, zoom bottom right, list of keys bottom
  left. One bar along the bottom shows the typed number, what to do next, the feet left to the start, Close and Return.
- **Right (336):** living area always on top; then the selected wall or area with its buttons; then warnings, the areas
  and the job details. "What is this area?" and the labels open here too, so nothing covers the sketch.

Keyboard:

| Keys | What they do |
|---|---|
| 30 → Return | a 30' wall to the right |
| → alone | dot jump |
| ↑ and → together | 45° |
| 10 A, then an arrow | another angle: the arrow picks the turn that leans its way; F flips it (30° to 150°) |
| 10 ↓ 9 ← Return | one angled wall from two taped legs |
| Space | Close, when one straight wall is left |
| Return with nothing typed | cursor and back |
| D M C L | Draw, Modify, Cursor, Labels |
| Tab, Shift Tab | next or previous wall or area in Modify |
| T, R, H, ⌘C, Delete, Esc | type, turn 45°, hide the number, copy, delete, let go |
| ⌘Z, ⇧⌘Z, ⌘0, ⌘K, ⌘E, ? | undo, redo, fit, find a job, export, list of keys |
| In "What is this area?" | a number answers the first open question, a letter picks the kind (G = Garage), Return saves |

Mouse:
- Clicking a wall or an area selects it, even from Draw when nothing is started. A click near a red dot still aims a wall.
- A selected wall or area can be dragged. Dragging anywhere else moves the view. On the phone that drag is a swipe, which
  works as an arrow; on the Mac it never draws.
- Clicks on the sketch do nothing while "What is this area?" is open. Picking another tool leaves the area with no type.

Mac choices approved with it (each was named to Caden first):
- One window instead of jobs, job page and sketch.
- Space for Close, two arrows together for 45°, number keys in the question.
- Clicking a wall switches to Modify by itself when no wall is started.
- Dragging empty space moves the view and never draws.

New on both the phone and the Mac (Caden was told in the same message and did not object; not asked about on its own):
- **An outline left open gets an amber note** ("An outline on Level 1 isn't closed. It is not in any total until it
  closes.") and counts in "1 to check". Before this it dropped out of the living area without a word. It is not shown for
  the outline being drawn right now.

Checks: the phone's 185 cases pass on both. The same 4 fail on the Mac page only because it says "Return" where the test
expects "enter". Drawn by keyboard and mouse in a browser, not on a real Mac app. In a browser ⌘N belongs to the browser;
the real app can use it for New Job.

Not designed yet: the PDF page. (The LiDAR scan is Round 8.)

### Round 7: the real app (2026-12-13)

Caden: "Build the sketcher." Built for iPhone and Mac from mockup 5, with the same drawing rules. **Waiting for Caden to
try it.** What differs from the mockup or was not in it:

- Apple's system font and icons instead of Inter and Lucide.
- Export PDF makes the plain placeholder page.
- Jobs: "Change folder" under the list on the iPhone; "Show Jobs in Finder" and "Keep Jobs In…" in the Mac's File menu.
  The job changed last is first. Long press (iPhone) or right-click (Mac) deletes, after asking.
- Adding a level while in Modify switches to Draw, since an empty level has nothing to modify.
- A name too wide for its area goes on two lines and stays in the middle.
- In a narrow Mac window the levels become a menu and the tool buttons lose their letters.
- The iPhone's date opens as a panel from the bottom.

**Changed in the audit** (2026-12-13; each has a test in `SketchEditingTests`, "From the audit")
- A corrected or pushed wall that brings an open outline back to its start closes it, the same as drawing there.
- A wall that doubles back over the one before it (32' and 2' back) becomes one wall when the outline closes.
- iPhone, Modify: with a number typed, a swipe is always an arrow, also when it starts on the picked wall.
- A tap on a red dot while a number is typed asks for a direction instead of dropping the number.
- Mac: 12'6, 12 6, 12-6 and 1,200 are refused with a hint (type 12.5). Space doesn't close while a number is typed. Delete says what
  it deleted, and holding it down stops at the typed number.
- "Pick type" for an area on another floor lets go of whatever was waiting on this one.

### Round 8: the LiDAR scan (2026-12-13, mockup 6)

Caden: "Let's design the LiDAR scan next." Clickable in the mockup (https://claude.ai/artifact/PCziSggmMoSc2gKWGGnqCD).
**Approved by Caden ("Yes, build it", 2026-12-13) and built into the app.** Caden tried it on their iPhone the same day: "Seems like it worked
great!"

**Decided by Caden**
- A wall shared with a neighbor is measured **to the middle**: half its thickness is added (ANSI-VERIFY #13).
- **No reminder to tape a wall.** A taped length can still be typed on any scanned wall, whenever Caden likes.

**Scanning (iPhone only)**
1. *Start:* Scan on the job page, or "Scan a level" in the sketch's level menu. Export PDF is hidden while nothing is drawn.
2. *Setup:* level (an empty one, or the next one up), kind of home, outside wall thickness. Nothing is picked for the
   thickness until Caden picks it; then the job remembers both.
   - Detached: every outside wall gets its full thickness.
   - Townhome: the same, and shared walls get half.
   - Condo unit: inside measurements, no wall added (ANSI-VERIFY #14).
3. *Camera:* one room at a time, a hint at the top, a small model of the room and the saved rooms at the bottom,
   one button: Finish room. (The model became the map of Round 10.)
4. *Room card:* size, sq ft inside, ceiling, and a name suggested from what the scanner saw (bed, toilet and tub, stove,
   sofa). This is Apple's on-device recognition, no internet and no Claude. When nothing says what it is, nothing is
   picked. Next room confirms it. "Garage" makes the room its own area, stopping at the garage side of the wall it
   shares with the house (same rule as ANSI-VERIFY #12).
5. *Pause:* for a call or a break. Rooms are saved one by one. To go on, point the phone at the last room. "Finish it
   later" leaves an amber note on the job; an unfinished scan is in no total.
6. *Check the level:* a plan of all rooms with the outline around them.
   - Two rooms up to 1 ft apart have an inside wall between them, and it counts.
   - A space with rooms all around it, or a pocket up to about 5 ft wide at the edge, is a **space nobody scanned**. The
     app never decides what it is: Scan it now / Stairs down (counted here) / Closet or wall (counted) / Open to below
     (left out, its own Open to Below area) / Outside (only at the edge, left out).
   - A wider place at the edge with scanned rooms on three sides asks **"Nothing scanned here"** (Round 10).
   - A room with a ceiling under 7 ft asks: Nonstandard (its own area) or Count it as finished (a beam or a duct).
   - Townhome: tap the walls shared with a neighbor.
   - Put in sketch waits until these are answered.
7. *Into the sketch:* one area in the sketcher like any drawn one. "What is this area?" opens filled in, to be confirmed.
   Sides land on 0.1 ft so they add up. Room names go in the middle of their rooms. Doors, windows and inside walls are
   not drawn. The level lands on the corner of the level below and can be dragged; that is only for looks. If the level
   already has a sketch, the scan goes next to it and nothing is replaced.

**Afterwards (iPhone and Mac)**
- A scanned area says "Scanned, 5.5″ walls" with Change (kind of home, thickness). Changing it gives exactly what a fresh
  scan with those walls would.
- A scanned wall has Full / Half / None for what was added to it.
- A taped length on a scanned wall first shows the difference ("Tape 35.8' · Scan 36'"), then Keep scan or Use tape.
  With Use tape the outline stays closed: the wall at the end of this one moves. (On a drawn area a new length still opens
  the outline, as before.) The card keeps saying what the scan said.
- The Mac cannot scan. It shows an unfinished scan as "Finish it on the iPhone".
- The job list is sorted by inspection date in the mockup. The real app puts the job changed last first; keep that.

**How a number is made** (worked out by rules, never by AI): inside faces from the scanner → rooms joined, inside walls
filled → each outside wall moved out by its full thickness, half or nothing → corners rounded to 0.1 ft once. Example from
the mockup, 21.52' × 35.08' inside, 5.5″ walls: detached 22.4 × 36.0 = 806.4; townhome with both long sides shared
22.0 × 36.0 = 792.0; condo unit 21.5 × 35.1 = 754.7.

**Added while building** (not in the mockup, small; Caden can veto)
- The thickness can also be typed, in inches, next to the three presets. The presets are still placeholders.
- The check page warns when two rooms overlap by more than 3 sq ft ("The overlap counts once…"), and when a room is not next
  to the others. Both are warnings; nothing is blocked or changed.
- Removing a scanned room asks first.
- Room names shrink, go on two lines or are left out so they stay inside their room on the plan.
- A length number is not printed inside an area that isn't on either side of its wall.
- The placeholder PDF page says in plain words how it was measured: scanned with an iPhone plus which outside walls, half for a
  wall shared with a neighbor, how many walls were set by tape. Text only; the page design still waits on section 12.

**Added in the audit** (2026-12-13; amber notes, nothing is blocked or changed)
- More than 4 ft of a room's outline without a wall behind it (wider than a doorway) is pointed out on the room page and the check page: "Kitchen: 8.4' without a
  wall". "Every wall is closed." is no longer said for such a room.
- Closing the app on "What is this room?" keeps the room. "Carry on" opens that page again.

**Known limit:** the app asks about enclosed spaces and pockets up to about 5 ft wide. A bigger notch at the edge, such as a whole
bath that was forgotten, shows on the plan but is not asked about.

**Scanner facts that shape the real build**
- Apple frames RoomPlan around one room of about 30 × 30 ft, about 5 minutes a scan and about 2,000 sq ft merged. Reports
  put the merge limit near 11 rooms in one go. So: save after every room, count rooms, suggest a new part of the house
  before the limit, split a great room over 30 ft.
- After an interruption the phone has to see the last scanned room again before it can go on.
- Studies put wall positions within a few centimeters, up to about 10 cm, and worse with mirrors, glass and clutter. That
  is why the tape comparison exists.
- It gives wall heights, so a low flat ceiling can be flagged. A sloped ceiling can't be told reliably: that stays a
  question for Caden.
- Scanned walls come slightly crooked. Square them up, and straighten jogs under about 3″.
- Rooms are only rectangles in the mockup. Angled walls need the same rules on real shapes.
- For the PDF: say which areas were scanned and which were taped (brief, source note).

**Checked:** 101 scan cases with hand-worked answers on top of the 185 drawing cases, all pass on the iPhone page, and the
screens were clicked through in a browser on both pages. The camera is a drawing and the house is made up, so nothing here
says how well a real scan works.

### Round 9: the net on the camera picture (2026-12-13)

Caden: "Is there a way to make it show the same kind of dot grid that CubiCasa uses?", with a screen recording of CubiCasa.
**Built to match the recording. Works on Caden's iPhone since the third version ("Yeah, that worked great", 2026-12-13).** Two earlier tries showed no net; why is below.

What the recording shows (73 seconds, one floor of an apartment):
- Not dots but ARKit's own 3D mesh as a wireframe: thin green triangles, 2 to 3 inches wide, one pixel thick. From a step back it
  looks like a dot grid. It lies on everything the LiDAR reaches: walls, floor, furniture, curtains, windows.
- It appears in patches, a moment after the phone points somewhere, and stays. A bare spot was not scanned yet.
- Furniture hides the net behind it.
- Whatever is too far away (about 15 ft) is darkened until you come closer. **Not copied**; not asked for.

In CadenCasa: the same net in the same green, with white lines around the walls found so far, through all rooms of a scan. It is
only something to look at; no measurement comes from it. After "Scan again" the net starts over.

**First try (Caden): no net; lined up "for the most part but not as well as CubiCasa"; sizes "appear to be" right.** The note on
the iPhone showed why: RoomPlan turns ARKit's mesh off when it starts. So now:
- The app weaves the net itself from the LiDAR depth, 2⅜ inch mesh, up to about 16 ft.
- The app draws the camera picture, the net and the white lines together in one view instead of laying the net over Apple's scan
  view. They can't drift apart on the screen any more. The white lines are the app's own now, not Apple's.
- Two scans of the same room before and after the first version agree within 0.15 ft.

**Second try: no net either.** RoomPlan replaces all of ARKit's settings when it starts, so the depth was off as well (259 of 259
pictures came without). So now:
- The app asks ARKit for the depth again as soon as RoomPlan runs, and leaves RoomPlan's other settings alone. Caden's separate
  Casa Grid copy does the same and got depth on 883 of 892 pictures on the same iPhone, with RoomPlan still finding walls.
- Until depth comes, or if it never does, the net is woven over the walls, floor and furniture RoomPlan has found, only where the
  camera looked at them from within 16 ft, and not across openings and open doors. This can't show that a sofa hides a spot
  RoomPlan never saw, so it is the stopgap and not the rule.

**RoomPlan or ARKit?** Caden asked whether to use ARKit instead, as CubiCasa does. Both are used: ARKit gives the picture and the
LiDAR depth for the net, RoomPlan
(which runs on ARKit) finds and measures the walls. ARKit alone has no idea what a wall or a room is; CubiCasa works that out
on its servers after the upload. The net could later serve as a second opinion on RoomPlan's walls.

### Round 10: the scan map, the missed room and the UAD 3.6 answers (2026-12-13)
Caden, with a picture as the example: "Add a mini map that shows the current floorplan as I'm building it, with an indicator that
shows where I'm currently pointing." And: "Add missed room question."

**The map** follows the picture: a dark see-through square at the bottom left with a faint grid, a blue dot for the phone, a white
cone for where it points, green lines for the room being scanned, and "n walls" under it.
- Rooms that are saved are white, the one being scanned is green and fills up once its walls close.
- North doesn't matter: the plan stays still and the dot and the cone move. Pointing at the floor shows where the top of the phone points.
- It always fits everything scanned so far plus 8 ft around the phone, and steps in or out instead of sliding all the time.
- A tap makes it as wide as the screen, another tap small again. It stays that way for the next room.
- Pause is now the round button at the bottom left, next to Finish room, as in the picture. The name of the room is in the middle at the top.
- While the phone doesn't know where it is, there is no dot.

**The missed room:** on the check page, "Nothing scanned here. About 4.8' × 12.3', next to Bedroom 1 and Bedroom 2. Outside, or a room
you missed?" with Scan it now / Outside, and Open to below on an upper level. It waits for an answer like the other questions, and
asks again if the place gets much bigger. A corner with rooms on two sides only is never asked about: it looks like an L-shaped house.

**UAD 3.6:** what counts is in `ANSI-VERIFY.md` and `HANDOFF.md`. On the screens and the PDF: "Apart from the house" and separate
finished, nonstandard and unfinished totals above and below grade; "Rooms in the GLA" with the others named as not counted;
"Declaration on the PDF, only if one applies" in the job's details. On the PDF a long name or type goes on below in its own column.

### Round 11: a ceiling that was not scanned (2026-12-13)
Caden: "If I don't scan an area floor to ceiling, it always assumes the ceiling is too short. CubiCasa does not seem to have this issue."
- A room where the scanner saw the top of no wall says **"ceiling not scanned"** in the grey line under its size, where the height
  was. No amber note, no question at the end, and it counts like any other room.
- The check page gets one grey line above "Tap a room to rename it…": "Ceiling not scanned in Bath 1: the height was not checked
  there." With several rooms they are all named, and "in any room" when it is every one. A garage is never named.
- A room where some tops were seen takes its ceiling from those walls only. A ceiling that was seen and is under 7 ft asks as before.

- **A ceiling just under 7 ft** (2026-12-13) says its height to a hundredth, so the question doesn't read "has a 7' ceiling":
  "Bedroom 1 has a 6.96' ceiling", and "ceiling 6.96'" on the room's page. Every other height stays to a tenth.

### Round 12: fewer dots (2026-12-13)
Caden sent two recordings of the sketcher: dots and dashed lines looked random, above all a blue dot up and to the left
after a diagonal drawn down to the right. He likes that CadenCasa suggests more points and angles than TOTAL, "but I
think it's overdoing it", and asked for a balance. The same walls were then drawn in TOTAL
(`TOTAL-SKETCHER.md`, "Dots while drawing"). Approved by Caden ("Yes, trim them"):

1. **Straight dots: only the next one each way**, counted from the end of the line (the waiting wall's end, else the
   last corner). Before, every lined-up place showed, from both ends of the waiting wall. A slanted wall in the way
   still counts as a stop. This is TOTAL's rule.
2. **Slanted dots: only real things.** A 45° arrow with no number goes to the next corner exactly on its line (the start
   counts) or to the drawn wall it meets. A place that is only level with a corner is no dot any more, so the lone dots
   far from the drawing are gone. With nothing real on the line: "No red dot that way." TOTAL has no slanted dots.
3. **Blue dot: only after a turn gentler than a square corner** (under 90°), which is what bay windows and octagons are
   made of. After a sharper turn the repeat doubles back across the drawing. In the recording the corner turned 154°
   and the dot landed 3.9' left of the first wall and 6.8' up.
4. **Kept, though TOTAL has neither:** the angle written at every corner that isn't square, and the green dotted line
   with the length back to the start.
5. Still true: every jump lands on a dot that was showing, and real corners are always dots.

Hand answers: `testOnlyTheNextDotEachWayShows` (the dots TOTAL showed, step by step), `testBlueDotOnlyAfterAGentleTurn`
(60° turn: the dot is at (10, 17.32)), `testSlantedArrows` (20 right, 20 up, ↙ meets the start at 28.3').

## Still to get from Caden
- Round 8: the real outside wall thicknesses used in the field.
- Finished sketch pages as they appear in a report (TOTAL, Aivre, TrueTracts) for the PDF page design.
- ~~Aivre's sub-options under Porch/Patio, Outbuilding and Misc.~~ Got them: `AIVRE-SKETCHER.md`, "Types".
- ANSI Z765-2021 text for rounding (#9), the garage common wall (#12) and the wall shared with a neighbor (#13).
