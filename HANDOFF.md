# Handoff (2026-12-12, updated after the first Mac run)

Work so far was done in a cloud session without a Mac. Moving to a local Claude Code session on Caden's Mac so the app can be built and tested in Xcode.

## Where we are against the build order (PROJECT_BRIEF.md §13)

| Step | Status |
|---|---|
| 1. Core model + manual entry + area math + PDF | **Done in code, merged to main. Logic tested (60 tests on Linux). App UI and PDF drawing never compiled — needs a first Xcode build.** |
| 2. RoomPlan capture on iPhone | Not started. Model and outward-offset geometry are ready for it. |
| 3. Editor (phone, Mac polish, iCloud sync) | Not started beyond basic Form-based screens. |
| 4. AI cleanup (Claude API) | Not started. `AILabelSuggestion` placeholder exists in the model. |
| 5. Mixed levels and QA (alignment, scan vs tape) | Not started. `LevelAlignment` exists in the model (visual only). |
| 6. Sketch page design | Drawing screen: clickable mockup under way (`docs/SKETCH-DESIGN.md`), combining TOTAL and Aivre. Caden approved the 20-item list on 2026-12-12 ("Round 3"); mockup 3 adds his feedback on mockup 2 ("Round 4": the garage becomes its own space, areas move alone, dot jump, 45° arrows, gap warning). Mockup 4 puts it all in the style of his Order Desk app and adds a jobs list and a job page ("Round 5"). Mockup 5 adds the Mac window with its keyboard and mouse ("Round 6"); Caden approved the Mac window as designed on 2026-12-12. Still to design: the PDF page and the LiDAR scan. PDF page: waiting on Caden's section 12 decisions. |
| 7. Bluetooth laser input | Later. |

## What's done
- **Model** (`Sources/CadenCasaCore/Model`): `Job → Structure → Level → Area`, plus walls (per-wall thickness override), openings, stairs, open-to-below, flags. All Codable.
- **Geometry**: shoelace area, perimeter, winding, point-in-polygon, self-intersection check, collinear cleanup, outward offset with per-edge distances (mitre corners, steps where collinear walls differ), rectangle breakdown of rectilinear shapes, ear-clipping triangulation, intersection area (overlap).
- **Hand entry**: perimeter walk parser (`R 42.5`, `L 12'6"`, `U 3 R 4`, `A 45 10`, `E/W/N/S`, commas, `#` comments, iOS smart quotes), closure check with plain-language fix ("Needs L 1.50 to close"), auto-close, quick shapes (rectangle, L-shape any corner), bump-outs/recesses, polygon → walk text (so quick shapes and bump-outs stay editable as text).
- **ANSI area report**: categories, line-by-line working (rectangle breakdown), totals, flags, rounding statement, measurement-method statement (tape vs LiDAR).
- **Sketch module** (placeholder): layout to `SketchPage` primitives, PDF via Core Graphics/Core Text, SwiftUI `Canvas` preview, SVG. Every side dimensioned; shared walls dimensioned once; GLA solid lines, non-GLA dashed; table paginates.
- **App**: `DocumentGroup` with one JSON file per job (`.cadencasa`), job screen (structures, levels, summary, PDF export via file exporter), level screen (preview, grade status, areas, flags), area editor (type, access, ceiling height, live perimeter entry with closure check, bump-out tool), area table screen.
- `docs/ANSI-VERIFY.md`: 11 rule details to check against the standard.

## In progress
Nothing running. All work is merged to main.

## Decisions made and why
- **Swift package + thin app.** All logic lives in `CadenCasaKit` so it is unit-testable with `swift test` without a simulator. The app only holds SwiftUI.
- **XcodeGen** (`project.yml`) instead of a committed `.xcodeproj`: it could be written without Xcode and avoids project-file merge conflicts.
- **Rendering isolated** in `CadenCasaSketch` behind plain primitives (`SketchPage`/`SketchElement`), so PDF, on-screen preview and PNG/SVG all draw the same thing and section 12 can replace the layout alone.
- **ANSI categories follow Fannie Mae's UAD 3.6 guidance** ("Standardizing Property Measuring Guidelines"): GLA; finished above grade nonstandard; finished below grade (+ nonstandard); unfinished above/below grade; noncontinuous finished; garage; carport; AZ room; porch; patio; balcony; other.
- **Low ceilings are reported, not excluded**: a finished area under 7 ft goes to the nonstandard line with a flag. A per-area override (with a note shown on output) covers exceptions such as beams/ducts.
- **Totals round once**: each total is the unrounded sum of its lines, rounded to the nearest whole sq ft (halves up). Line areas show to 0.1 sq ft so the table is auditable.
- **Only exterior-basis polygons count.** Interior (scanned room) polygons are display only; scanned GLA will come from the offset exterior outline.
- **Detached structures** (including casitas/ADUs) are never added to the main dwelling's GLA; their finished area is labeled "not in dwelling GLA".
- **Job file is plain JSON** for now; will become a file package when photos are added (step 3).
- **Repo setup**: main started with an empty commit so step 1 could go through PR 1, which Caden approved and which is now merged.

## Assumptions made without asking
- Wall-thickness presets are placeholders (2x4 stucco 5.5", 2x6 stucco 7.5", block 9.5"); default exterior wall 6". Caden to set real values.
- Closure tolerance 0.06 ft (typed to 0.1 ft).
- Sloped-ceiling 50% rule uses the room area excluding the under-5-ft part as the denominator.
- AZ room is non-GLA by default (its own line); change the type to Finished when it qualifies.
- Below-grade finished area with no interior access goes to below-grade nonstandard.
- PDF page is US Letter with 0.5" margins (Aivre requirements unknown).
- Walk entry uses math orientation: U is toward the top of the sketch; `A` angles are counter-clockwise from right.
- Bundle ID `com.cadenflint.cadencasa`, document type `com.cadenflint.cadencasa.job`, iOS 17 / macOS 14 minimum, iPhone only on iOS.

## Known issues
- **First Mac run (2026-12-12)**: builds and runs on macOS (Xcode 27.2), signed with the Personal Team. Checked by hand: open a job, level and area screens, live sketch preview, perimeter entry (parse errors, closure message, "Add closing side"), undo, save, close and reopen, area table. PDF checked from the same `PDFRenderer.pdfData` call the Export button uses: US Letter, totals correct. Fixed: job showed "Edited" on open (identical write-back from text fields); area table showed the casita's total on the main house GLA row and labeled the casita line GLA.
- **Not yet checked by hand**: the Export PDF save sheet completing (it opens with the right default name), the Add area / Add structure menus, typing into text fields, iPhone.
- PDF page 2 holds only the rounding/method statements and flags when the table nearly fills page 1. Section 12.
- macOS form layout repeats some labels (e.g. "Exterior wall (in) … inches", "Width (ft) Width (ft)" in the bump-out tool): a TextField's title shows next to its LabeledContent label. Cosmetic; leave for the editor work.
- Placeholder sketch: dimension labels can collide with area labels or neighbouring shapes (e.g. a patio against the house); "Open to below" label overlaps its outline. Leave for section 12.
- Rotated vertical dimension text and text baselines in the SwiftUI preview are approximate.
- Area editor: entry start point is stored per area (`entryStart`); older areas without it fall back to the bottom-left corner.
- Auto-close of a non-closing walk can create a zero-width spike if the miss lies along the first side; the closure message is the safer path.
- No undo/redo beyond what SwiftUI documents give for free; no structure delete UI; open-to-below and sloped ceilings have model + rules but no UI yet.
- No CI configured on GitHub.

## Not built or tested (needs Xcode, a Mac or an iPhone)
- Any app run on Mac or iPhone; document open/save; PDF export through the file exporter.
- Visual check of the real PDF (only an SVG render of the same layout was checked).
- iCloud Drive sync, signing/provisioning, TestFlight.
- Everything RoomPlan.

## Next steps, in order
1. ~~Run `swift test` on the Mac~~ and ~~build with XcodeGen~~: done. Homebrew is at `/opt/homebrew/bin` (Claude's shell does not load `~/.zprofile`, so call it by full path).
2. Caden: export a PDF from the app and check it imports into Aivre (page size/margins).
3. Caden reviews `docs/ANSI-VERIFY.md` against the Z765-2021 text; update rules and tests.
4. Build and run on the iPhone (paid developer account, signing).
5. Step 2: RoomPlan capture (save after every room, StructureBuilder merge, convert to 2D, square-up, exterior offset), with the crash-resilience test from brief §14.
6. Section 12 sketch design once Caden supplies reference material; then step 3 editor, step 4 AI, step 5 mixed levels.
