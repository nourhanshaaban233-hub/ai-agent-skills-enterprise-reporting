---
name: report-structure-upload
description: Turn a department's "new structure" Excel plus its old report reference into report rows in DT New (rpt_reportreference) - draft sheet for review, mapping explained, no folders created. Use when the user sends a new report/folder structure file and old reports (Report Calendar Reference CSV or the Report Reference table) and says "generate / upload the reports".
---

# Reports from a new structure file

Load `dataverse-migration-rules` first. Scripts are in `PDL\scripts`. The latest version is `hr3_draft.py` (read-only draft) plus `hr3_upload.py` (dry run / `--apply`).

## The user's rules for this job (29 Oct 2026, HR v2)
1. **Only structure rows WITH an "Old report name" are reports.** Rows without one, or with ".", are folders.
2. **The old name must exist in the report reference.** Take the metadata from the Report Reference table: the HR-department row with that name in DT New. That covers frequency, due weekday and day, region, BU, function, category, PDCA, reviewers, KPIs, processes, track submission and so on.
   - If the name is only in `Report Calendar Reference (4).csv`, take the metadata from the calendar.
   - If it's in neither, don't upload it; list it on a "Not uploaded" tab.
3. **Location comes from the structure row:** team, channel, Folder 1/3/4/5. Paths only from the user's structure file; never sub-folders a mapping file invents. Use the deepest existing folder, else the channel, else blank. **No folders are created.**
4. **One report per structure row.** The same old report in several folders becomes several reports, each with the SAME frequency and due rule.
   - Weekly reports appear 4 times in the calendar (W1–W4) but are ONE report.
   - The structure file's own Frequency loses to the report's; flag the disagreement.
5. **Names:**
   - name = the old report name
   - key = unique (for example `HR_<channel>_<old name>`, plus " - <folder>" when repeated)
   - Uploaded Name = the structure's auto name when it has no «placeholder», else the key
6. **Old reports:** ask. The last choice was "replace all": delete the department's reports (backup first), then create the new ones. Reports from other uploads that day were excluded.

## Steps
1. **Profile both files:** columns, counts, pre-header rows. Header rows can be on row 4; find the row that starts with "Team".
2. **Compare with DT New:** check that the channels exist (team names differ, e.g. "Region A Operation" is "RGA Operation", "&" is "and"). Count how many structure folder levels exist.
3. **Explain the mapping** and ask the open decisions with AskUserQuestion: environment, metadata source, old reports, missing folders.
4. **Build the draft Excel** (`hr_new_structure\HR upload draft v2 - DT New.xlsx` is the model). Tabs: How mapping works / Upload sheet / Not uploaded / Folders needed (not created) / Old reports to delete. **Wait for the user to review it.**
5. **Dry run, then `--apply`** on approval: delete the old reports, then create the new ones. Log to `apply_log*.csv`, add the log to `make_changelog.py`, and verify.
6. If the user wants it undone, write a rollback from the backup (the `hr_rollback.py` pattern).

## Earlier variants (for reference)
- `fin_reports.py`: Finance replace.
- `tr_upload.py`: Transformation, created folders. It was later removed, and folder creation is no longer allowed.
- `ophr_upload.py`: Operation + HR mapping (1). Its HR part was rolled back.
