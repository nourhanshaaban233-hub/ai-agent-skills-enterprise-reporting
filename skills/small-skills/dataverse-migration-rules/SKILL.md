---
name: dataverse-migration-rules
description: Load FIRST before reading or writing DT New or Live Dataverse (reports, folders, channels, plans, submissions, site images). Holds the user's standing rules, environments, sign-in, backups and the Excel change log. Use for any "upload / migrate / delete / fix" request on the SharePoint & Teams tables.
---

# Dataverse migration: rules and setup

## Environments
| Name | URL |
|---|---|
| DT New (staging, change here first) | https://yourorg.crm.dynamics.com |
| Live (production) | https://yourorg.crm.dynamics.com |
| SharePoint Admin (old source) | yourorg |

- Python: `C:\Users\nourhan-shabaan\AppData\Local\Programs\Python\Python314\python.exe -u <script>` (`python` is not on PATH).
- Sign-in: `C:\Users\nourhan-shabaan\Desktop\data\sharepoint Plan\tracker_auth.py`. Scripts monkeypatch `A._credential` with `InteractiveBrowserCredential(login_hint="user@contoso.com")` and stop unless WhoAmI's e-mail equals it.
- Get ONE token per script and reuse it, so the user isn't asked to sign in on every request. Never run two sign-in scripts at once (MSAL "state mismatch").
- When the sign-in times out (600 s), tell the user and re-run. Use the newest browser sign-in tab and close the old ones.
- All scripts are in `C:\Users\nourhan-shabaan\Desktop\data\PDL\scripts\`. Each one opens with a comment saying what it does and whether it writes.

## The user's standing rules (never break these)
1. **Ask before every write.** Run a read-only dry run first, show the counts and lists (CSV / Excel in PDL), and wait for an explicit yes. This applies to every write, especially in Live. A yes covers only what it was given for.
2. **Never create folders** (`and_channelfolderplan`) when uploading reports. Use the deepest existing folder, else the channel only, else leave channel and folder blank. The "Live reports data quality" dashboard monitors the blanks. Missing folders are only LISTED (a "Folders needed" tab).
   - Copying folders that already exist in DT New to Live during a mirror is allowed, but say so.
3. **Back up before any delete:** a JSON of every column. Deletes are guarded to the IDs in the backup.
4. **Rows keep their original IDs** when copied DT New → Live. Plans in Live are reused by `and_sourcerow`, then by team + channel name.
5. **Live mirrors DT New** (the user said "full mirror … override with the values of the updates"). Patches skip rows that already exist, so after every patch run `plan_diff.py` to sync plan columns. Show the differences first (team names, site URLs, target action).
6. **Lookups to tables outside the solutions** use the same ID, else ONE row with the same name (users: same e-mail), else they are left empty. Outside tables are never changed.
7. **Only the migration tables are written** (21 tables). Every script has a hard guard on entity sets.
8. **Log everything in Excel:** `PDL\migration_change_log.xlsx`, rebuilt by `scripts\make_changelog.py`. Add a section for each new operation log (one sheet + a Summary row), then re-run it.
9. **Report key** `rpt_reportkey` must be unique (alternate key `rpt_uniquereportkey`). The file's "Auto report name" goes into **Uploaded Name**: `shpoint_uploadedname` (DT New only; Live does NOT have the column yet). When the auto name repeats, the key gets " - <leaf folder>", then " (2)".
10. **Restrict cascades:** `rpt_submissionfile.rpt_submission` and `rpt_reportsubmission.rpt_latestfile`. To clear submissions: empty `rpt_latestfile`, delete the files, then delete the submissions (`sub_clear.py` / `dtn_sub_clear.py`).
11. Don't re-copy submissions to Live unless the user asks.
12. Anything the user may want undone gets a rollback script that uses the backup (example: `hr_rollback.py`).
13. Use plain, short wording in replies; don't recap the whole history.

## Key tables
- **Channel plans:** `and_teamschannelplan` (`and_targetaction` Keep / Add / Archive / Delete, `and_sharepointsiteurl`, `and_sourcerow`, `shpoint_archivinglink`)
- **Folders:** `and_channelfolderplan` (`_and_channelplan_value`, `and_folderpath`, `and_isolddata`)
- **Reports:** `rpt_reportreference`
  - lookups: `shpoint_relatedsite`, `shpoint_relatedfolder`, `rpt_department`, `rpt_region`, `rpt_businessunit`, `rpt_function`
  - cycle: `rpt_frequency`, `rpt_dueweekday`, `shpoint_duedayofmonth`, `rpt_tracksubmission`
- **Submissions:** `rpt_reportsubmission` / `rpt_submissionfile`
- **Homepage hero image:** `shpoint_sharepointsitesinformation`. Image column `shpoint_siteimage`, linked by `shpoint_relatedsite`.
- **Members:** `hx_channelmember` (by `hx_upn`)

## How each kind of job was done
Read `PDL\PLAYBOOK.md` before starting a job. It shows the method, the API calls and the script to copy for:
- schema (tables / columns)
- app components and publishing
- flows
- copies and patches
- updates
- deletes and rollbacks
- report uploads
- images
- dashboards
- web resource code
- Excel

## Related skills
`live-team-patch`, `report-structure-upload`, `site-hero-images`, `reports-data-quality`. The full history is in `PDL\SESSION_HANDOFF.md`.
