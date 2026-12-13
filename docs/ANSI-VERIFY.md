# ANSI Z765-2021 rules to verify

The rules below were implemented from Fannie Mae's "Standardizing Property Measuring Guidelines"
(UAD 3.6 FAQ) and secondary summaries, **not** from the standard itself. Each needs checking
against the actual ANSI Z765-2021 text. Code locations are in `Sources/CadenCasaCore/AreaRules/`.

| # | Rule as implemented | Source | Check |
|---|---|---|---|
| 1 | Finished area needs a ceiling of at least 7 ft. Under 7 ft → reported as *nonstandard* finished area and flagged (never dropped). | Fannie FAQ | Exceptions for beams, ducts and other obstructions (commonly cited as 6'4") are **not** modelled. Use the per-area override with a note for now. |
| 2 | Sloped ceiling: any portion under 5 ft is excluded (shown as a deduction line). The room is standard if ≥50% of its remaining area is 7 ft or higher. | Fannie FAQ | Is the 50% measured against the whole room or the area excluding the under-5-ft part? Code uses the latter. |
| 3 | Any level partly or wholly below grade is below grade. | Fannie FAQ Q15 | Matches; user sets grade status per level. |
| 4 | Openings to the floor below (two-story foyers) are deducted from the level they open on. | Fannie FAQ | Confirm the deduction is the opening's footprint at the upper level. |
| 5 | Stairs count on the level they descend from. No deduction is made for a stair on the upper level. | Fannie FAQ | Confirm the lower level also includes the floor area under the stairs. |
| 6 | Finished area reached only through unfinished space → nonstandard. Attached finished area with no direct interior access → noncontinuous, outside GLA. | Fannie FAQ Q18 | How does the standard treat a *below-grade* area with no interior access? Code puts it in below-grade nonstandard. |
| 7 | Garages, carports, porches, patios, balconies, unfinished areas and AZ rooms are never GLA. AZ room is its own line. | Brief | An AZ room that is heated, cooled and finished may qualify as finished area; change its type to Finished when it does. |
| 8 | Detached structures (including casitas/ADUs) are reported on their own and never added to the main dwelling's GLA. | Fannie FAQ Q7 | ANSI applies to ADUs; confirm reporting. |
| 9 | Rounding: dimensions shown to 0.1 ft; line areas to 0.1 sq ft; each total is the **unrounded** sum, rounded once to the nearest whole sq ft, halves up. | Fannie FAQ | Confirm the standard's rounding order and tie rule. Alternative would be rounding each line first. Caden (2026-12-12) wants area figures to **one decimal** "per ANSI"; check whether the standard means one decimal for dimensions only, with final totals to whole sq ft. Until then the sketcher shows one decimal and the PDF totals show whole sq ft. |
| 10 | Hand-entered levels are exterior taped dimensions; no wall thickness added. Scanned levels get the exterior offset (step 2). | Brief | — |
| 11 | Page size: US Letter, 0.5" margins. | Placeholder | Confirm what Aivre expects. |
| 12 | Garage cut out of the exterior outline: Caden tapes the garage to the **garage side** of the wall it shares with the house, so that wall's thickness stays in the house's finished area. | Caden, 2026-12-12 | Confirm the standard puts a garage/house common wall in the finished area. In the app the garage line is drawn where it was taped and no thickness is added, so the wall stays in the house. |
| 13 | Wall shared with a neighbor (townhome, rowhouse): a scanned level adds **half** the wall's thickness, so the area goes to the middle of the wall. In the app since 2026-12-13; each wall can be changed to Full, Half or None. | Caden, 2026-12-13 | Confirm the standard measures attached homes to the center of the common wall. |
| 14 | Apartment-style condo unit: a scanned level adds **no** wall; the area is the inside perimeter. In the app since 2026-12-13. | Fannie Mae Selling Guide B4-1.3-05 | Confirm, including whether inside walls count (the design counts them). A townhome-style condo is measured like a townhome. |
