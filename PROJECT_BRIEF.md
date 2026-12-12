# Project brief: LiDAR floor plan and GLA app (personal appraisal tool)

## Status

Concept phase. Everything below is agreed **except the sketch page design (section 12)**, which is still being defined from reference material (screenshots and recordings of TOTAL by a la mode, Aivre and TrueTracts). Ask before making visual or layout decisions about the sketch output, and treat section 12 as a placeholder until it is filled in.

---

## 1. What this is

A personal iPhone and Mac app for a residential real estate appraiser (Arizona Certified Residential; mostly single-family homes and condos). It replaces CubiCasa-style services:

1. Scan a home on site with the iPhone LiDAR scanner (Apple RoomPlan), or enter measurements by hand, or mix both.
2. Clean up the plan automatically: deterministic geometry, plus Claude AI for labels and flags.
3. Edit the plan on the phone or the Mac: rename rooms, move walls, set area types.
4. Calculate ANSI Z765-compliant GLA and other areas.
5. Export a PDF sketch page and area table that gets imported into the appraisal software (Aivre).

**Goal:** finish each job on site in most cases, with smooth, precise editing on the Mac when changes are needed.

### Non-goals

- Not a commercial or App Store product. One user.
- No Android, no web app, no server backend (iCloud sync only).
- No direct integration with appraisal software. PDF import is enough.

---

## 2. Platforms and stack

- **One SwiftUI multiplatform app** with iOS and macOS targets, sharing the model, geometry, area math, editor and PDF code.
- **iOS:** requires an iPhone Pro with LiDAR. RoomPlan (iOS 17+ for MultiRoom / `StructureBuilder`) for capture.
- **macOS:** editing and export only (no scanning).
- **Sync:** each job is a document (e.g. a `FileDocument` / package) stored in iCloud Drive, so it is on the Mac by the time the user is back at the desk. No custom backend.
- **AI:** Claude API called directly from the app. Keep the model ID in settings, not hard-coded. Store the API key in the Keychain.
- **PDF:** generated natively (PDFKit / Core Graphics).
- **Distribution:** personal. The free Apple ID provisioning expires every 7 days, so plan for a paid Apple Developer account and TestFlight.

---

## 3. Data model

```
Job
 ├─ address, order number, inspection date, notes
 ├─ defaultExteriorWallThickness (inches, taped on site at a door jamb)
 ├─ wallThicknessPresets (user-defined, e.g. "stucco 2x4", "block")
 └─ Structures[]            (main house, detached garage, casita/guest quarters, shed…)
     └─ Levels[]            (first floor, second floor, basement…)
         ├─ source: scanned | manual
         ├─ gradeStatus: aboveGrade | belowGrade
         ├─ alignment transform (to place it over other levels in the drawing)
         ├─ exteriorOutline (polygon, exterior dimensions)
         ├─ Areas/Rooms[]
         │   ├─ polygon, label, type (GLA, garage, AZ room, patio, porch, unfinished, guest quarters, other non-GLA…)
         │   ├─ ceilingHeight (+ flag if under 7 ft / sloped)
         │   ├─ source: scanned | manual
         │   ├─ AI suggestions + confidence, user-confirmed flag
         │   └─ photos (optional)
         ├─ Walls[] with optional per-wall exterior thickness override
         ├─ Openings[] (doors, windows, openings), Stairs[], detected objects
         └─ Flags[] (AI or geometry warnings, dismissible)
```

Scanned and hand-measured data share this model. Everything downstream (area math, editor, PDF) must treat both the same way.

---

## 4. On-site workflow (iPhone)

1. **Create a job:** address, order number, exterior wall thickness (one tap from a preset, or type the taped value).
2. **Add a structure and a level**, then choose **Scan** or **Measure by hand** for that level.
3. **Scan room by room** with `RoomCaptureView` / `RoomCaptureSession`.
   - After each room, show a quick review card with the room's shape and the AI's best-guess label. Confirm with one tap or pick an alternative.
   - **Persist after every room** so a crash only loses the current room.
   - Merge rooms on a level with `StructureBuilder`.
4. **Tag areas as you go:** GLA, garage, AZ room, patio, guest quarters, below grade, etc.
5. **Ceiling height:** taken from the scan, flagged automatically when under 7 ft.
6. **Optional room photos:** these help AI labeling and double as interior photos.

### RoomPlan limits (design around them)

- Apple frames RoomPlan around a single room up to about **30 × 30 ft (~900 sq ft)**, with scans under about 5 minutes.
- Multi-room scan-and-merge is positioned at about **2,000 sq ft total**.
- On iPhones, developers report `exceedSceneSizeLimit` after **about 11 rooms** in one session (iPads do better).
- So: one session per floor or wing for larger homes, and split great rooms over ~30 ft into two scans. The app should guide this. Show a room counter and suggest starting a new section.
- Handle `RoomCaptureSession.CaptureError` (especially `exceedSceneSizeLimit`, `worldTrackingFailure`, `deviceTooHot`) and `StructureBuilder` merge errors gracefully, without losing saved rooms.
- Developers report a spike in RoomPlan crashes on iOS 27, which is another reason to save after every room.

---

## 5. Hand measurement entry (manual levels)

Modeled on traditional appraisal sketch programs:

- **Walk the perimeter:** start at a corner and enter each side as direction + distance (e.g. `R 42.5`, `D 28`, `L 12`, plus angled sides). The shape draws live as the user types.
- **Closure check:** flag the error if the last side doesn't return to the start, and show by how much.
- **Quick shapes:** rectangle, L-shape, and "add a bump-out to this wall".
- **Taped dimensions are exterior dimensions.** No wall thickness is added to manual levels. Only scanned levels get the exterior offset.
- **Mixed levels:** e.g. first floor measured by hand, second floor scanned. To align levels in the drawing, the user taps a matching corner (or the stairwell) on each level. Alignment is visual only. Each level's area is calculated independently.
- **Scan vs. tape comparison:** if a level has both a scanned footprint and a taped outline, show the difference in area and per side. Use it as a QA check.
- **Later (not v1):** Bluetooth laser measurer input that fills in the selected side.

---

## 6. Garages and outbuildings

- Each garage, casita, shed etc. is its own **Structure** with its own outline and area table.
- They can be scanned or entered by hand. Hand entry is the fallback for cluttered garages that scan poorly.
- Detached structures appear as separate shapes on the sketch, and their area is reported outside GLA.

---

## 7. Geometry pipeline (deterministic, no AI)

RoomPlan returns **interior wall surfaces** of each room, plus openings, stairs and detected objects. It does not say which side of a wall the thickness is on, so the app has to infer it from the geometry.

1. Convert each `CapturedRoom` to 2D (floor-plane) polygons: walls, openings, objects.
2. **Square up:** snap near-90° corners to 90°, merge nearly collinear wall segments, close small gaps. Use tunable tolerances.
3. Build the level's interior footprint as the union of room polygons. Gaps between adjacent rooms are interior walls.
4. **Exterior outline:** offset the outer boundary of the footprint **outward** by the exterior wall thickness, using per-wall overrides where set. Manual levels skip this step.
5. Compute areas from the exterior outline (GLA) and from room polygons (per-room areas for display only).
6. Generate geometry flags: overlapping rooms, unexplained gaps (possible missed closet or room), outline not closing.

All of this must be covered by unit tests with known shapes.

---

## 8. ANSI Z765 area rules

Implement as deterministic, testable rules. **Verify every rule against the actual ANSI Z765-2021 text before finalizing.** The user can provide the standard.

- Finished area is measured to the **exterior finished surface** of outside walls (detached homes).
- **Below-grade** areas (wholly or partly below grade) are reported separately from above-grade GLA.
- **Garages, unfinished areas, and porches/patios** are not GLA. Report them in separate area lines.
- **Ceiling height:** finished area generally needs at least 7 ft. Handle sloped-ceiling rules as written in the standard. Flag areas instead of silently excluding them.
- **Stairs:** openings to the floor below are not counted on the upper level. Stairs count on the level they descend from, per the standard.
- **Rounding:** follow the standard's rules for measurement precision and final square-footage rounding, and state the rounding on the output.
- The area table should show its work: dimensions and subtotals per area, so the calculation can be audited.

---

## 9. AI cleanup (Claude API)

AI handles judgment calls only. **Geometry and area math are never done by AI.**

- **Input:** JSON describing each room (polygon, dimensions, ceiling height, openings, detected objects such as toilet, bathtub, sink, stove, refrigerator, bed, washer/dryer, stairs), adjacency, plus optional room photos.
- **Output (structured JSON):**
  - Suggested room labels with confidence and two or three alternatives. Examples: toilet + tub or shower = full bath, toilet only = half bath, stove = kitchen.
  - Suggested merges, e.g. a closet into its bedroom.
  - Flags with plain-language explanations, e.g. "Hall area is larger than its walls. Missed closet?"
  - An above-grade room / bedroom / bath count summary for the report.
- Suggestions are never applied silently. The user confirms or overrides each one (one tap on site).
- Must degrade gracefully with no connection. The app still works and the AI pass runs later.

---

## 10. Editor (iPhone and Mac)

**Main tabs:** Scan, Plan, Areas, Export.

**Plan screen (reference mockup discussed):**

- Header: address, current level, exterior wall thickness, and a status chip (e.g. "AI cleaned").
- 2D plan with room labels and dimensions. The selected room is highlighted, and flagged areas are shown with a dashed warning style.
- Bottom sheet for the selected room: name, area, ceiling height, AI label chips to pick from, and a GLA / non-GLA toggle.
- Flag banner(s).
- Summary tiles: GLA (ANSI), garage, other areas.

**Editing actions:**

- Rename a room, change its area type, drag walls, type an exact wall length.
- Override the exterior thickness on a single wall (e.g. where siding meets stucco).
- Add outdoor areas (patios, porches) by typing dimensions. RoomPlan is indoor only.
- Toggle between a **room view** (interior detail) and an **appraisal sketch view** (exterior outline, a dimension on every side, area table).
- Undo / redo everywhere.

**Phone:** tap-first, built so a job can be finished on site.

**Mac:** fast and precise. Click a wall and type its length, tab between rooms, keyboard shortcuts, full undo/redo, export straight to a chosen folder.

---

## 11. Export

- **PDF sketch page** (primary output, imported into Aivre): the sketch plus the area calculation table.
- **Source note:** the PDF states which areas were LiDAR-scanned and which were hand-measured, to support the report's measurement-method statement.
- PNG of the sketch.
- Summary of rooms and areas (above-grade room / bed / bath counts; GLA, garage and other areas).
- On Mac: save to a user-chosen folder.

---

## 12. Sketch page design: PENDING

To be defined from the user's reference material covering TOTAL (a la mode), Aivre and TrueTracts: what they like and dislike in each. Topics still to be decided:

- Drawing and entry interactions
- Room labels and area-type labeling
- Area table layout
- Finished sketch page: line weights, dimension placement, fonts, legend, area summary
- Editing behavior
- Program-specific features to borrow

**Until this section is filled in, use a plain placeholder sketch style and keep the rendering code isolated (one renderer module) so it can be redesigned without touching the model or math.**

---

## 13. Suggested build order

1. **Core model + manual entry + area math + PDF.** Testable on the Mac without any scanning: create a job, hand-enter levels and structures, calculate ANSI areas, export a PDF. Unit tests for the geometry and area rules.
2. **RoomPlan capture on iPhone:** room-by-room scanning, save after every room, merge per level, convert to the 2D model, square-up and exterior offset.
3. **Editor:** full phone editor, then Mac editor polish, iCloud document sync.
4. **AI cleanup:** Claude API labels, merges, flags, room counts, with the confirm/override UI.
5. **Mixed levels and QA:** level alignment, scan-vs-tape comparison.
6. **Sketch page design** once section 12 is final.
7. **Later:** Bluetooth laser input.

## 14. Testing

- Unit tests for polygon ops, outward offset, closure check, and every ANSI rule, using known shapes with hand-calculated answers.
- Field validation: scan homes that are also hand-measured and track the scanned-vs-taped difference over time.
- Crash resilience: kill the app mid-scan and confirm saved rooms survive.

## 15. Open questions

- Final sketch design (section 12).
- Exact ANSI text for sloped ceilings, stairs and rounding (verify against the standard).
- Default wall-thickness presets (to be set by the user from field measurements).
- Whether the PDF needs a specific page size or margins for Aivre import.
