# CadenCasa

Personal iPhone + Mac app for measuring homes and calculating ANSI Z765 GLA, replacing CubiCasa.
See the project brief for the full plan. Built so far: the sketcher for iPhone and Mac, ANSI area
math, and a placeholder PDF sketch page, with unit tests. No scanning yet.

## Layout

| Path | What it is |
|---|---|
| `Sources/CadenCasaCore/Model` | `Job → Structure → Level → Area`, walls, openings, stairs, open-to-below, flags. Codable. |
| `Sources/CadenCasaCore/Geometry` | Polygon area/perimeter, outward offset (per-wall thickness), rectangle breakdown, overlap. |
| `Sources/CadenCasaCore/Sketcher` | The drawing rules: keypad, arrows, snapping, areas, levels, warnings, undo. |
| `Sources/CadenCasaCore/Jobs` | One file per job, and turning a sketch into the levels the area report reads. |
| `Sources/CadenCasaCore/ManualEntry` | Not used by the app now. Perimeter walk (`R 42.5`, `U 28'6"`, `U 3 R 4`, `A 45 10`), closure check, quick shapes, bump-outs. |
| `Sources/CadenCasaCore/AreaRules` | ANSI rules and the area report (GLA, nonstandard, below grade, garage, etc.). |
| `Sources/CadenCasaSketch` | **The only rendering code.** The sketch on screen, and the placeholder PDF page. |
| `App/Shared`, `App/iPhone`, `App/Mac` | The SwiftUI app: jobs, saving and fields are shared; each device has its own screens. |
| `Tests/` | Unit tests for geometry, drawing, job files, hand entry, ANSI rules and the sketch layout. |
| `docs/ANSI-VERIFY.md` | Every rule detail that still needs checking against the ANSI Z765-2021 text. |

## Running the tests

On the Mac, in Terminal from the repo folder:

```sh
swift test
```

## Building the app

The Xcode project is generated from `project.yml` so it never has merge conflicts:

```sh
brew install xcodegen
xcodegen
open CadenCasa.xcodeproj
```

Pick the CadenCasa scheme, choose "My Mac" or your iPhone, and run. Set your team under
Signing & Capabilities the first time.

## Drawing cheat sheet

- **iPhone:** type a length, swipe or tap an arrow, then enter. With no number, an arrow jumps to the next red dot.
- **Mac:** type a length, press an arrow key, then Return. Space closes the outline. Press `?` for all keys.

Sides are taped outside, so no wall thickness is added.
