# Handoff (2026-12-13, after the audit, the UAD 3.6 answers, the scan map, the ceiling that was not scanned, the safety fixes and fewer dots in the sketcher)

## Where we are against the build order (PROJECT_BRIEF.md §13)

| Step | Status |
|---|---|
| 1. Core model + manual entry + area math + PDF | **Done.** The PDF page is still the plain placeholder. |
| 2. RoomPlan capture on iPhone | **Built** from the approved design (`docs/SKETCH-DESIGN.md`, Round 8). Caden tried it on their iPhone on 2026-12-13: "worked great". The green net on the camera picture (Round 9) works since its third version ("Yeah, that worked great"). |
| 3. Editor (phone, Mac, iCloud sync) | **The sketcher is built** for iPhone and Mac from the approved mockup. Installed on Caden's Mac and iPhone; no feedback yet. Sync: see "Where jobs are kept". |
| 4. AI cleanup (Claude API) | Not started. `AILabelSuggestion` placeholder exists in the model. |
| 5. Mixed levels and QA (alignment, scan vs tape) | Scanned and drawn levels mix in one job, and a taped length is compared with the scan. Alignment is by dragging. |
| 6. Sketch page design | The app's screens are designed (`docs/SKETCH-DESIGN.md`, Rounds 1 to 10). The PDF page waits on Caden's section 12 decisions. |
| 7. Bluetooth laser input | Later. |

## How the app is put together
- **Drawing rules** (`Sources/CadenCasaCore/Sketcher`): `SketchDoc` is what is saved (levels, walls, areas, labels); `Sketcher` is the state while drawing (keypad, arrows, cursor, selection, undo). No UI in it, same rules on both devices; `Sketcher.Device` only changes wording.
- **Screen picture** (`Sources/CadenCasaSketch`): `SketchScene` places walls, numbers and names; `SketchSheet` and `SketchPicture` draw them; `Sketcher+Touch` turns a touch or click into a step.
- **PDF page** (`SketchLayout`, `PDFRenderer`): placeholder. `SketchLayout+Sketch` feeds it from the sketcher, with an untyped area or an unclosed outline listed under Flags.
- **Scan rules** (`Sources/CadenCasaCore/Scan`): `RoomPieces` turns the scanner's walls into room outlines, `ScanShape` joins rooms and adds the outside walls, `ScanCheck` is what the check page asks, `Sketcher+Scan` puts the result in the sketch. No camera in it, all tested.
- **Scan screens** (`App/iPhone/Scan`): `RoomCamera` is the interface; `SurfaceNet` (in `CadenCasaCore/Scan`) weaves the green net from LiDAR depth, `FoundRoom` stands in for the depth with what RoomPlan found, `ScanNet` draws it and the white wall lines into the picture; `LidarCamera` is RoomPlan plus the app's own camera picture (one AR session, the world map saved after every room to find the place again); `PretendCamera` walks a made-up house and is used only in the simulator. `ScanPose` is where the phone is and which way it points, about ten times a second; `ScanMap` (in `CadenCasaSketch`) draws it on the plan so far. `App/Shared/ScanSetupForm` is the kind of home and wall thickness, on both devices.
- **Jobs** (`Sources/CadenCasaCore/Jobs/JobFolder.swift`): one JSON file per job, `.cadencasa`, named after the street.
- **App**: `App/Shared` (jobs, saving, fields, "What is this area?"), `App/iPhone`, `App/Mac`. `App/CadenCasaApp.swift` picks the one for the device.
- The old form screens are gone. `ManualEntry` (typed perimeter walks) is still in Core and tested, but no screen uses it.

## Where jobs are kept
- Each device keeps its own jobs until a folder is picked: "Change folder" under the jobs list on the iPhone, File > Keep Jobs In… on the Mac. Picking the same iCloud Drive folder on both is how they share jobs. A free Personal Team cannot use the app's own iCloud storage.
- **The shared folder has not been tried on two real devices**, and neither has editing the same job on both at once.
- **Rules for saving** (rewritten in the audit, tested in `JobFolderTests` and `JobLibraryTests`):
  - Nothing is ever written over that this device hasn't seen. A file that changed elsewhere, can't be read or was put aside by
    iCloud becomes a job of its own, in a file with the street and the next free number ("5 Elm St 2").
  - Looking at the file and writing it is one turn at the file (`JobFolder.save`), and a new job's name is claimed in that turn.
    Eight saves at the same moment keep eight versions. Tried in a real iCloud Drive folder on this Mac, not on the iPhone.
  - A job that can't be deleted stays in the list, and its last changes are saved or kept on the device like any other.
  - Work done while the folder is being read wins over what was read (`JobFolder+Merge`). A file that can't be read is not a deleted one.
  - "Change folder" only counts once every job has arrived. The files left behind on the device go to a "Moved" folder next to them.
  - A picked folder that is away (iCloud signed out, disk not connected) is never made anew. The app says so, keeps new jobs on the
    device and adds them when the folder is back.
  - What can't be saved is kept in Application Support/Unsaved Jobs (`JobRescue`) and tried again every 15 seconds. The Mac asks
    before quitting if even that failed.
  - Every file carries a `"format"` number: 1, 2 when the job has a declaration, or 3 while a scan that is not in the sketch yet
    has a room whose ceiling was not scanned (`JobFolder.format(of:)`). **Raise it whenever a file gets something an older app would lose**; an
    older app then leaves the file alone instead of dropping that part.
- Saving is automatic. A new job nobody filled in is dropped. Deleting asks first, then moves the file to the Trash (Mac) or Recently Deleted in Files (iPhone).
- Files from the first version are not listed by themselves. Opening one adds a converted copy; the original is not touched.

## Decisions made and why
- **Swift package + thin app.** All logic is testable with `swift test`, without a simulator.
- **XcodeGen** (`project.yml`) instead of a committed `.xcodeproj`. Run `xcodegen` after adding or removing files.
- **Rendering isolated** in `CadenCasaSketch`, so section 12 can replace the PDF layout alone.
- **UAD 3.6 decides what counts** (Caden, 2026-12-13, all in `UADRulesTests`): a building of its own is never GLA, whatever type it was given, and is flagged (`SketchDoc+House`: the house is the connected group with the most living area); above and below grade each have separate finished, nonstandard and unfinished totals; bedrooms and baths are counted in the GLA only, the others are named as not counted; above and below grade on one level is flagged; stairs count on the floor they go down from, so nothing suggests "Open to Below" for them; a declaration can be put on the PDF. Condo PDFs keep "ANSI Z765-2021".
- **ANSI categories follow Fannie Mae's UAD 3.6 guidance**: GLA; finished above grade nonstandard; finished below grade (+ nonstandard); unfinished above/below grade; noncontinuous finished; garage; carport; AZ room; porch; patio; balcony; other.
- **Low ceilings are reported, not excluded**: under 7 ft goes to the nonstandard line with a flag.
- **A ceiling the scan didn't see is not a low one** (Caden, 2026-12-13: "if I don't scan an area floor to ceiling, it always assumes
  the ceiling is too short"). A wall the camera never followed up ends where it stopped looking. Apple's scanner says for every wall
  whether it saw the top edge (`completedEdges`); only such walls say how low a ceiling is (`RoomPieces.ceiling`). With no top seen
  the room says "ceiling not scanned", asks nothing and counts like any room; the check page has one grey line naming those rooms.
- **Totals round once**, from the unrounded sum. The sketcher shows one decimal; the PDF totals show whole sq ft. Open: ANSI-VERIFY #9.
- **Only exterior-basis polygons count.** Interior (scanned room) polygons are display only.
- **Detached structures** are never added to the main dwelling's GLA.
- **Small additions and differences from the mockup** are listed in `docs/SKETCH-DESIGN.md`, Round 7.

## Assumptions made without asking
- Wall-thickness presets are placeholders (2x4 stucco 5.5", 2x6 stucco 7.5", block 9.5"); default exterior wall 6". Caden to set real values.
- Sloped-ceiling 50% rule uses the room area excluding the under-5-ft part as the denominator.
- AZ room is non-GLA by default (its own line).
- Below-grade finished area with no interior access goes to below-grade nonstandard.
- PDF page is US Letter with 0.5" margins (Aivre requirements unknown).
- Bundle ID `com.cadenflint.cadencasa`, document type `com.cadenflint.cadencasa.job`, iOS 17 / macOS 14 minimum, iPhone only on iOS, portrait only.

## What was checked (2026-12-13)
- `swift test`: 275 tests pass (139 core, 120 sketch, 16 for the app's job list). Mac and iPhone builds succeed.
- **The safety fixes** each have a test that fails on the code before them: the shared wall (282, not 276), the two garages,
  the ceiling at 6.96 ft, the damaged job files, the eight saves at once, the delete that fails, finding the place (`PlaceCheck`)
  and the net's limit. The camera's own part of them only compiles here: see Not checked.
- **The ceiling that was not scanned**, in the simulator: the made-up house's bath has walls that end at 6.2 ft with no top seen.
  Its page says "ceiling not scanned" without the amber note, and the check page asks nothing about it and has the grey line.
- **The question about a missed room**, on 500 made-up houses: all 4,847 edge rooms with rooms on three sides are asked about when left out, and complete houses get no question, also with fronts that step back up to 3 ft.
- **In the simulator:** the scan map small and big over five rooms, pause, closing the app in the middle, the missed-room question and Scan it now, the new totals, a building apart from the house, the declarations, and the PDF of that job.
- **The audit** (2026-12-13), with throwaway tools that are not in the repo:
  - Caden's six real scans: the outline lies on the measured walls. The same walls measured in two scans agree within 1 to 3 inches,
    5 at worst. The newest scan had 12.7 ft of outline nobody saw a wall for, and the app said nothing; now it does.
  - 4,800 made-up houses, true size known: with perfect walls a typical house is 3.5 sq ft low (from rounding each side to 0.1 ft;
    worst 0.6%). With walls off by an inch 95% are within 9 sq ft.
  - 2,100 made-up homes from scan to sketch: the check page and the sketch always say the same. Changing the wall thickness later
    gives what a fresh scan would within 4.3 sq ft.
  - Areas, overlaps and cutouts against a second way of working them out, thousands of cases: no double counting.
  - Drawing: about a million random steps (pad, keys, taps, drags, undo, floors) on iPhone and Mac rules before the fixes and 1.5 million on the fixed
    version: no crash, undo exact, typed lengths kept, nothing counted twice. Outlines that touch or cross themselves are pointed out.
  - Independent reviews of the area math, the saving and the drawing; every finding was checked again before it was fixed.
- **In the simulator after the audit:** files from the older version open; a room that was measured but not named survives closing the
  app; the amber note about a side without a wall.
- **The scan**, with a made-up house: in the iPhone simulator setup, rooms, names, pause, finish later, scan again, remove, all questions, townhome and typed walls, second level, tape comparison; in a test copy of the Mac app the wall, tape and area settings and the unfinished-scan note. Totals were checked by hand.
- **Mac**, by scripted clicks and keys in a copy of the app, with pictures: drawing, angles, the area question, selecting and dragging, levels, labels, copy, delete, undo, shortcuts, search, new job, notes, date, narrow window, saving and reopening.
- **iPhone simulator**, by hand: jobs, job page, drawing screen, tool and level menus, cards, pinch zoom, date, notes, export sheet, delete and Recently Deleted.
- The two files from the first version that were on the Mac open correctly (read only).

## Not checked
- **The camera's new limits, on a real iPhone** (`LidarCamera`; none of it runs in the simulator). Finding the place gives up
  after 25 s ("The iPhone didn't find its place again."), a room that isn't worked out after 30 s is given up ("Working out this
  room took too long…"), an interrupted scan waits for the scanner's last word before the next room starts, and a hot phone
  weaves the net more slowly. What to look for: after a break, pointing at the last room still picks the scan up; "Finish room"
  still gives the room within a few seconds; nothing says "took too long" on an ordinary room. `net.txt` notes each of these.
- **Whether Apple's scanner reports wall tops the way the ceiling rule expects, on a real iPhone.** Scan one room up to the ceiling
  and one without looking up. The first should show its height, the second "ceiling not scanned". `net.txt` in the scan's folder
  now has a line per room: walls, how many tops were seen, and every wall's height. If a room that was scanned to the ceiling
  still says "not scanned", a really low ceiling would go unasked: the grey line on the check page is where that shows.
- **The scan map on a real iPhone.** The direction follows from Apple's camera axes and is tested with numbers, but nobody has walked with it yet.
- **Heat and battery on a long scan.** The net itself works on Caden's iPhone 17 Pro Max (iOS 27.3). RoomPlan replaces ARKit's settings when it starts, so `LidarCamera.askForDepth` asks for the depth again while it runs. `net.txt` in the scan's folder (Application Support/Scans) is now a log of what was asked, what ARKit's settings were, and how many looks came from the LiDAR or from what was found.
- **Scan accuracy against a tape.** Scans agree with each other, but nothing was compared with a tape yet, and closing the app in the middle and carrying on was not tried.
- Real use by Caden on a job.
- Finishing a PDF export through the Mac save window, and importing a PDF into Aivre.
- Placing a copied area on the iPhone; right-click delete on the Mac.
- The Mac's "Your last changes couldn't be saved" question when quitting: the rule behind it is tested, the window itself was not seen.

## Known issues
- PDF page 2 holds only the statements and flags when the table nearly fills page 1. Placeholder labels can collide. Section 12.
- Sloped ceilings have model and rules but no screen; the scan only asks about low flat ceilings.
- **A left-out corner room, or one with rooms on only two sides, is not asked about** (up to 384 sq ft in the made-up houses). It looks the same as an L-shaped house. The scan map is where to see it.
- There is no "Noncontinuous" type in the sketcher. Finished area that touches no other finished area is counted and flagged.
- UAD 3.6's own totals for a unit also take in rooms below grade and in nonstandard area. The PDF names those as "Not counted", so they can be added by hand where a form wants them.
- The words of the declarations are the app's own, not the standard's: `docs/ANSI-VERIFY.md` #16.
- Lines on the PDF are rounded one by one, so they can miss the total by 0.1, and the printed sides of a line don't always multiply to its area. The totals are the exact ones.
- Saving and reading one job's file happens on the main thread. With a slow iCloud file the app could stall for a moment.
- A closing miss under 0.05 ft (0.6 inch) is taken as closed without a word: a last wall typed 19.96 becomes 20.0. Below what is printed.
- Two open outlines whose ends meet are not joined. Both are flagged; draw one of them over to the other's start.
- A jog shorter than 0.3 ft counts in the area but prints no number.
- The Mac does not take feet and inches (12'6 is refused with a hint to type 12.5).
- `ScanMemory` forgets the place of a scan after 60 days, also for one that isn't finished.
- No CI on GitHub.
- Homebrew is at `/opt/homebrew/bin`; Claude's shell does not load `~/.zprofile`.

## Casa Grid (compared 2026-12-13, retired the same day)
Casa Grid was a copy of this project from just after PR #22, built on separately at `/Users/cadenflint/CadenCasaGrid` (branch
`codex/grid-scanner`, app "Casa Grid", `com.cadenflint.cadencasa.grid`). Caden prefers this app's scan screen and had its
safety fixes brought over (below). **Caden had the folder deleted on 2026-12-13** ("Just delete it"), without a backup: it was
never on GitHub. It was moved to the Mac's Trash, so it is gone for good once the Trash is emptied. The "Casa Grid" app was
removed from Caden's iPhone the same day, at Caden's word, with any jobs saved only inside it.
- **Never open one job in both apps.** Each drops the other's saved parts when it saves (Grid: tape checks, original room outlines,
  return checks, scan warnings; here: declarations, the format number, the room waiting for a label), and Grid counts a detached
  finished building as GLA.
- **Faults Grid had fixed, now fixed here too** (2026-12-13, each with a test):
  - Townhome: a shared-wall mark is for the one wall its spot lies on (`ScanShape.marks`), not for every wall on that line.
  - A scan of nothing but separate garages is placed.
  - A ceiling is held against 7 ft to a hundredth of a foot, not a tenth: 6.96 ft asks, and the pages say "6.96'". Wall tops
    that read on both sides of 7 ft (6.8 and 7.2) ask too; before, the 6.8 was taken for the scanner's wobble.
  - A job file with a number twice, an area or label on a level that isn't there, or a number near `Int.max` is refused
    (`SketchDoc` decoding) and shows as a file that can't be read. Before, `Int.max` stopped the app at every start.
  - Saving and deleting: see "Where jobs are kept".
  - Scanning: time limits for finding the place and for working out a room, late answers are left out, a hot phone weaves the
    net more slowly, the net keeps 4,096 blocks at most, and a place that can't be saved is noted in `net.txt`.
  - "inf" is not a length.
- **Looked at and left:**
  - The scan goes on to the next room when a save fails. The room is in the job, a copy is kept on the iPhone, the alert says
    so and the save is tried again every 15 s. Stopping the scan in the middle of a house would be worse.
  - "No wall behind this side" is still not carried into the sketch once the scan is placed. Where it would show is a question
    for the page design.
  - A place that can't be saved is not said on the screen. The place saved after an earlier room still works.
- **Was only in Grid, not brought over, and gone with it:** saved tape checks against the original inside outline, Mark
  position / Check return, a whole-unit room total, simulator tests of the scan screens. If Caden wants one of these, it is
  built here from scratch. Its hide-net button, distance shading and "move closer" were not wanted.
- **From Grid's field notes:** a closed mirrored closet door left a 2.9 ft gap in the walls and the room came out 45 sq ft too
  big. The follow-up tests (mirror covered; closet scanned from inside) were never run.

## Next steps, in order
0. Caden scans one room up to the ceiling and one without looking up, and says what each shows (see Not checked).
1. Caden scans a few rooms with the new map and says whether the dot and the direction are right.
2. Caden checks one scanned room against a tape, with the crash test from brief §14, and gives the real outside wall thicknesses.
3. Caden uses the sketcher on a real job and exports a PDF into Aivre (page size, margins); fix what comes up.
4. Section 12: design the PDF page. Needs finished sketch pages from TOTAL, Aivre or TrueTracts, with address and client blacked out.
5. Caden checks `docs/ANSI-VERIFY.md` against the Z765-2021 text, above all the wording of the declarations (#16).
6. Step 4 AI.
