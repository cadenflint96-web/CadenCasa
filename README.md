# CadenCasa

Personal iPhone + Mac app for measuring homes and calculating ANSI Z765 GLA, replacing CubiCasa.
See the project brief for the full plan. This is **build step 1**: core model, hand entry,
ANSI area math and a placeholder PDF sketch page, with unit tests. No scanning yet.

## Layout

| Path | What it is |
|---|---|
| `Sources/CadenCasaCore/Model` | `Job → Structure → Level → Area`, walls, openings, stairs, open-to-below, flags. Codable. |
| `Sources/CadenCasaCore/Geometry` | Polygon area/perimeter, outward offset (per-wall thickness), rectangle breakdown, overlap. |
| `Sources/CadenCasaCore/ManualEntry` | Perimeter walk (`R 42.5`, `U 28'6"`, `U 3 R 4`, `A 45 10`), closure check, quick shapes, bump-outs. |
| `Sources/CadenCasaCore/AreaRules` | ANSI rules and the area report (GLA, nonstandard, below grade, garage, etc.). |
| `Sources/CadenCasaSketch` | **The only rendering code.** Placeholder sketch layout, PDF (Core Graphics), SwiftUI preview, SVG. |
| `App/Shared` | SwiftUI multiplatform app: document per job, level and area editors, area table, PDF export. |
| `Tests/` | Unit tests for geometry, hand entry, ANSI rules and the sketch layout. |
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

## Hand entry cheat sheet

One side per line (or separated by commas), starting from any corner:

- `R 42.5`, `L 12`, `U 28'6"`, `D 28` — right, left, up, down (`E W N S` also work)
- `U 3 R 4` — an angled side by rise and run
- `A 45 10` — an angled side at 45° (counter-clockwise from right), 10 ft long

Sides are taped outside, so no wall thickness is added. The closure check tells you how far
off the last side lands and offers the closing side.
