---
name: live-team-patch
description: Migrate everything for one department/team (all 21 migration tables) from DT New to Live as a mirror, e.g. "migrate all Finance / HR / Transformation data to live". Dry run, copy with original IDs, delete Live rows DT New no longer has (if asked), sync plan columns, log.
---

# Patch one team from DT New to Live

Load `dataverse-migration-rules` first. Scripts are in `PDL\scripts`.

## Steps
1. **Make the team's script pair** by copying an existing pair and changing only the scope lines:
   - `live_dryrun_hr.py` / `live_copy_hr.py` is the newest template. It picks reports by channel OR department.
   - Set `TEAMS = {...}` to lowercase DT New team names (for example `{"finance"}`, `{"hr", "hr - central", "hr operation", "hr business-unit-a"}`) and `DEPTS = {...}` to department names.
   - Change `OUT`, `SNAP` and the log names (`live_<team>_log.csv`, `live_<team>_created_rows.csv`, `live_<team>_errors.csv`).
   - Write the files as UTF-8 **without BOM**, or open them with `encoding="utf-8-sig"` in the `exec` of the copy script.
2. **Dry run** (read-only): `python -u live_dryrun_<team>.py`. Show the table of create / skip / lookups per table, the plans to CREATE (for example a channel Live doesn't have), the lookups left empty, and the Live rows of this team that DT New no longer has.
3. **Ask the user**, as a mirror decision: create the missing rows, and delete the Live rows that DT New no longer has (backup first, as with `live_hr_delete.py`)?
4. **Apply:** delete first (if approved), then `python -u live_copy_<team>.py`. It re-runs the dry run, batches POSTs with continue-on-error, fills `rpt_latestfile` afterwards, and checks the Live counts.
   - Page visits (`shpoint_userwebvisit`) can show +1 because people browse during the copy. That's fine.
5. **Sync plan columns:** set `PLAN_TEAMS="team1,team2"` and run `python -u plan_diff.py` (read-only). Show the differences. Values that "differ", rather than just being empty in Live, need a look (team rename, site URL, target action).
   - On a yes: set `PLAN_COLS` to the columns (or all of them in `live_plan_columns\plan_column_differences.csv`) and run `python -u plan_diff.py --apply`.
   - Re-run until no differences remain.
6. **Completeness check** (optional): `ft_gap.py` shows every row related to the team in all 21 tables, and whether its ID is in Live. Plans show as "missing" because Live reuses its own IDs; judge rows only.
7. **Log it:** add the new logs to `make_changelog.py`, using the tuple lists in sections 10b, 10c, 10d and 11, then run it.
8. **Remember it:** add a line about the patch to memory `dtnew-migration.md` and to `SESSION_HANDOFF.md`.

## Done so far (29 Oct 2026)
- Patch 1: HR + CG.
- Finance: Finance team + department, including 1 test submission.
- Transformation: then completed with the Digital Transformation and Business Transformation Dept. archive plans.
- HR patch 2: full mirror. 515 old Live HR reports were deleted.
- Operation (CG) reports are NOT in Live yet. Add the Uploaded Name column to Live first (schema change; ask).
