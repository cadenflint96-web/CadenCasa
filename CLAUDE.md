# CLAUDE.md

**Before doing anything, read `PROJECT_BRIEF.md` (the spec) and `HANDOFF.md` (where the work stands, decisions, assumptions, known issues, next steps).**

## Who and what
- Owner: Caden, Arizona Certified Residential appraiser (mostly single-family homes and condos).
- Personal SwiftUI iOS + macOS app replacing CubiCasa: RoomPlan LiDAR scan or hand entry, ANSI Z765 GLA math, Claude AI for labels/flags only, PDF sketch page + area table imported into Aivre. One user, no backend, iCloud document sync, not for the App Store.

## Standing rules
- **Sketch page design (brief section 12) is still pending.** Ask Caden before any visual or layout decision on the sketch/PDF output. Keep all rendering in `Sources/CadenCasaSketch` with the placeholder style, so it can be redesigned without touching the model or math.
- **ANSI rules must be verified against the actual ANSI Z765-2021 text**, which Caden can provide. Open questions are tracked in `docs/ANSI-VERIFY.md`; update it when a rule is confirmed or changed.
- Geometry and area math are deterministic and never done by AI. AI suggestions are never applied without the user confirming.
- Flag questionable areas instead of silently excluding them.
- Hand-entered (taped) dimensions are exterior; never add wall thickness to manual levels. Only scanned levels get the exterior offset.
- Every geometry and ANSI rule gets a unit test with a hand-calculated answer.

## Build and test
- Core and sketch logic: `swift test` from the repo root.
- App: `brew install xcodegen && xcodegen && open CadenCasa.xcodeproj`. The `.xcodeproj` is generated and git-ignored; edit `project.yml` instead.
- Package layout: `CadenCasaCore` (model, geometry, hand entry, ANSI rules), `CadenCasaSketch` (all rendering), `App/Shared` (SwiftUI).
