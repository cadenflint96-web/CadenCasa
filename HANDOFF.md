# Handoff (2026-12-13, after the third version of the net)

## Where we are against the build order (PROJECT_BRIEF.md §13)

| Step | Status |
|---|---|
| 1. Core model + manual entry + area math + PDF | **Done.** The PDF page is still the plain placeholder. |
| 2. RoomPlan capture on iPhone | **Built** from the approved design (`docs/SKETCH-DESIGN.md`, Round 8). Caden tried it on their iPhone on 2026-12-13: "worked great". The green net on the camera picture (Round 9) did not show in its first two real tries; the third version is **not yet tried on a real iPhone**. |
| 3. Editor (phone, Mac, iCloud sync) | **The sketcher is built** for iPhone and Mac from the approved mockup. Installed on Caden's Mac and iPhone; no feedback yet. Sync: see "Where jobs are kept". |
| 4. AI cleanup (Claude API) | Not started. `AILabelSuggestion` placeholder exists in the model. |
| 5. Mixed levels and QA (alignment, scan vs tape) | Scanned and drawn levels mix in one job, and a taped length is compared with the scan. Alignment is by dragging. |
| 6. Sketch page design | The app's screens are designed (`docs/SKETCH-DESIGN.md`, Rounds 1 to 9). The PDF page waits on Caden's section 12 decisions. |
| 7. Bluetooth laser input | Later. |

## How the app is put together
- **Drawing rules** (`Sources/CadenCasaCore/Sketcher`): `SketchDoc` is what is saved (levels, walls, areas, labels); `Sketcher` is the state while drawing (keypad, arrows, cursor, selection, undo). No UI in it, same rules on both devices; `Sketcher.Device` only changes wording.
- **Screen picture** (`Sources/CadenCasaSketch`): `SketchScene` places walls, numbers and names; `SketchSheet` and `SketchPicture` draw them; `Sketcher+Touch` turns a touch or click into a step.
- **PDF page** (`SketchLayout`, `PDFRenderer`): placeholder. `SketchLayout+Sketch` feeds it from the sketcher, with an untyped area or an unclosed outline listed under Flags.
- **Scan rules** (`Sources/CadenCasaCore/Scan`): `RoomPieces` turns the scanner's walls into room outlines, `ScanShape` joins rooms and adds the outside walls, `ScanCheck` is what the check page asks, `Sketcher+Scan` puts the result in the sketch. No camera in it, all tested.
- **Scan screens** (`App/iPhone/Scan`): `RoomCamera` is the interface; `SurfaceNet` (in `CadenCasaCore/Scan`) weaves the green net from LiDAR depth, `FoundRoom` stands in for the depth with what RoomPlan found, `ScanNet` draws it and the white wall lines into the picture; `LidarCamera` is RoomPlan plus the app's own camera picture (one AR session, the world map saved after every room to find the place again); `PretendCamera` walks a made-up house and is used only in the simulator. `App/Shared/ScanSetupForm` is the kind of home and wall thickness, on both devices.
- **Jobs** (`Sources/CadenCasaCore/Jobs/JobFolder.swift`): one JSON file per job, `.cadencasa`, named after the street.
- **App**: `App/Shared` (jobs, saving, fields, "What is this area?"), `App/iPhone`, `App/Mac`. `App/CadenCasaApp.swift` picks the one for the device.
- The old form screens are gone. `ManualEntry` (typed perimeter walks) is still in Core and tested, but no screen uses it.

## Where jobs are kept
- Each device keeps its own jobs until a folder is picked: "Change folder" under the jobs list on the iPhone, File > Keep Jobs In… on the Mac. Picking the same iCloud Drive folder on both is how they share jobs. A free Personal Team cannot use the app's own iCloud storage.
- **The shared folder has not been tried on two real devices**, and neither has editing the same job on both at once.
- Saving is automatic. A new job nobody filled in is dropped. Deleting asks first, then moves the file to the Trash (Mac) or Recently Deleted in Files (iPhone).
- Files from the first version are not listed by themselves. Opening one adds a converted copy; the original is not touched.

## Decisions made and why
- **Swift package + thin app.** All logic is testable with `swift test`, without a simulator.
- **XcodeGen** (`project.yml`) instead of a committed `.xcodeproj`. Run `xcodegen` after adding or removing files.
- **Rendering isolated** in `CadenCasaSketch`, so section 12 can replace the PDF layout alone.
- **ANSI categories follow Fannie Mae's UAD 3.6 guidance**: GLA; finished above grade nonstandard; finished below grade (+ nonstandard); unfinished above/below grade; noncontinuous finished; garage; carport; AZ room; porch; patio; balcony; other.
- **Low ceilings are reported, not excluded**: under 7 ft goes to the nonstandard line with a flag.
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
- `swift test`: 176 tests pass (107 core, 69 sketch). Mac and iPhone builds succeed.
- **The scan**, with a made-up house: in the iPhone simulator setup, rooms, names, pause, finish later, scan again, remove, all questions, townhome and typed walls, second level, tape comparison; in a test copy of the Mac app the wall, tape and area settings and the unfinished-scan note. Totals were checked by hand.
- **Mac**, by scripted clicks and keys in a copy of the app, with pictures: drawing, angles, the area question, selecting and dragging, levels, labels, copy, delete, undo, shortcuts, search, new job, notes, date, narrow window, saving and reopening.
- **iPhone simulator**, by hand: jobs, job page, drawing screen, tool and level menus, cards, pinch zoom, date, notes, export sheet, delete and Recently Deleted.
- The two files from the first version that were on the Mac open correctly (read only).

## Not checked
- **The third version of the net on a real iPhone.** RoomPlan replaces ARKit's settings when it starts: no mesh (first try) and no `sceneDepth` (second try, 259 of 259 pictures without). `LidarCamera.askForDepth` asks again while RoomPlan runs. That this works on Caden's iPhone 17 Pro Max (iOS 27.3) was seen in Casa Grid, a separate copy of this project in `~/CadenCasaGrid` with its own app ID: 883 of 892 pictures with depth. Not seen yet in this app: the net itself, how well it sits on real walls, heat on a long scan. `net.txt` in the scan's folder (Application Support/Scans) is now a log of what was asked, what ARKit's settings were, and how many looks came from the LiDAR or from what was found.
- **Scan accuracy.** Caden's first scan worked, but nothing was compared with a tape yet, and closing the app in the middle and carrying on was not tried.
- Real use by Caden on a job.
- Finishing a PDF export through the Mac save window, and importing a PDF into Aivre.
- Placing a copied area on the iPhone; right-click delete on the Mac.

## Known issues
- PDF page 2 holds only the statements and flags when the table nearly fills page 1. Placeholder labels can collide. Section 12.
- Sloped ceilings have model and rules but no screen; the scan only asks about low flat ceilings.
- The scan does not ask about a missed space at the edge that is wider than about 5 ft (Round 8, known limit).
- No app icon. No CI on GitHub.
- Homebrew is at `/opt/homebrew/bin`; Claude's shell does not load `~/.zprofile`.

## Next steps, in order
1. Caden tries the sketcher on their iPhone and Mac; fix what comes up.
2. Caden exports a PDF and checks that it imports into Aivre (page size, margins).
3. Section 12: design the PDF page. Needs finished sketch pages from TOTAL, Aivre or TrueTracts, with address and client blacked out.
4. Caden checks `docs/ANSI-VERIFY.md` against the Z765-2021 text, first #9 (rounding), #12 (garage wall) and #13 (wall shared with a neighbor).
5. Caden tries the net and checks one room against a tape (see Not checked), with the crash test from brief §14; fix what comes up. Ask for the real outside wall thicknesses.
6. Step 4 AI.
