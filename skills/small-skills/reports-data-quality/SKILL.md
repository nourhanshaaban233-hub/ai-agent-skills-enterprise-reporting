---
name: reports-data-quality
description: Re-run the Live report data-quality checks (blank or missing data that blocks the reporting cycle) and refresh the "Live reports data quality" dashboard + Excel. Use when the user asks for report gaps, blockers, missing columns, or to refresh the dashboard after changes.
---

# Live reports data quality

Load `dataverse-migration-rules` first. It only reads, so nothing in Live changes.

- **Dashboard:** <artifact-link>. It's a Dashboard-type artifact; the page and datasets are in its store, edited with the ArtifactData tool. It's private until the user shares it.
- **Excel:** `PDL\live_reports_data_quality.xlsx`, with the tabs Summary / Issue rows / Per report.

## Refresh
1. `python -u PDL\scripts\rq_checks.py`: reads Live and writes `scripts\rq_data.json` plus the Excel.
2. `python PDL\scripts\rq_files.py`: makes `scripts\rq_dash\{summary,checks,issues,fill,dept}.json`.
3. Upload each JSON as an asset with the Artifact tool: publish, `url` = the dashboard, `asset: true`, one file per call.
4. ArtifactData `batch`: `update` each `datasets/<id>` with the new `source.url` and `updated: {at, by}`. Pin `if_version` (read it first with `query` on `datasets`).
5. Change the page note's snapshot time with `str_replace` on `files/index.html` field `text`, and the lede's "biggest gaps" sentence if it changed. Pin `if_version`. The page uses the one-writer rules: text lives in the HTML and numbers in `data-draw` drawings.
6. Read `data/users/me` doc `check`. If there's no document or it shows `checking`, then `passed` or gone means it's fine.

## The checks (`rq_checks.py`)
**Blocker:**
- no frequency
- weekly without a due weekday
- monthly without a due day of month
- quarterly or yearly without a month/day rule
- tracked report without a frequency
- no channel
- channel is Archive/Delete
- folder belongs to another channel
- no Site URL
- no Document Library

**High:**
- tracked report with no reviewers
- no Receiving or Submitting Position
- no department / file type
- status not Active

**Warning:**
- no category
- no folder
- old-data folder
- Site URL ≠ channel's site
- folder path ≠ folder
- generic or placeholder names
- duplicate names in the same channel + folder
- has a frequency but isn't tracked

**Info:**
- no region / BU / function
- no file name prefix
- no default file status

**State (29 Oct 16:23):** 300 reports in Live, 232 with a blocker (no frequency 166, no channel 55, monthly without a due day 49). Ask the user which columns the cycle engine really uses for due dates.
