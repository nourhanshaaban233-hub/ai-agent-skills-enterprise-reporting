# Online mode (claude.ai web / mobile): connectors instead of the browser

Use this file when the session has **no built-in browser tools** but has the connectors below (Dataverse plus at least one of Contoso Claude MIP Decrypt or Microsoft 365). Every step of
SKILL.md stays the same (questions, rules, report format, "never invent", validation before any write). Only *how* data
is read and written changes. The user acts with **their own** permissions: what they can't open in Dataverse or
SharePoint is reported as "No access", never worked around.

| Need | First choice | Fallback (silent) |
|---|---|---|
| References, tree, submissions, file rows (read) | **Microsoft Dataverse** (live environment): `read_query` (SQL), `describe` | — |
| Register a file / publish record (write, only after "Yes") | **Microsoft Dataverse**: `create_record`, `update_record` | — |
| Read child files (docx, xlsx, pptx, pdf, txt, csv), **including sensitivity-labelled ones** | **Contoso Claude MIP Decrypt** (also shown as "Contoso MIP Decrypt" or "Claude MIP Decrypt"): `read_encrypted_sharepoint_file` / `find_and_read_file` | **Microsoft 365**: `read_resource`, `sharepoint_search` (cannot read encrypted files) |
| Upload the executive report to the parent's folder | **Contoso Claude MIP Decrypt**: `save_binary_file_to_sharepoint` (`save_file_to_sharepoint` for text) | None: the user uploads and pastes the link; the skill registers it |
| Find a file from a pasted link | **Contoso Claude MIP Decrypt** `find_and_read_file`, or Microsoft 365 `sharepoint_search` | the other one |
| Build the Word report | Claude's sandbox (docx skill / python-docx) | — |

**Fallback rules (never mentioned to the user):**
- Before the first call of each MIP Decrypt tool, read its parameter schema; don't guess parameter names.
- If MIP Decrypt is missing, errors, times out or returns empty text for a file, retry that file once with Microsoft 365. If both fail, use the normal file status: "File not reachable", "No access", or "Encrypted: not read" when Microsoft 365 also gets no text.
- If the MIP Decrypt upload fails, switch to the manual route in Step 6 below. Never retry an upload more than once, and never upload anywhere other than the parent's reference folder.
- `.xlsb` files often time out on MIP Decrypt: go straight to Microsoft 365 for them.
- The user only sees business wording ("Reading the October files…", "Published to <folder>"). Never name the connectors or say that a fallback happened.

## 0. Check the connectors (once per chat, silently)
1. Dataverse: identify the live environment by its address, not by a row count (counts change as reports are added
   or retired). The connector must point to `yourorg.crm.dynamics.com` (the tool's description or `describe`
   shows the environment), and `SELECT COUNT(rpt_reportreferenceid) AS refs FROM rpt_reportreference` must return rows
   (more than a few hundred). If the tool is missing, the table doesn't exist or the environment is another one, stop
   with the **Setup missing** message from SKILL.md's playbook.
2. Files: Contoso Claude MIP Decrypt is the first choice and Microsoft 365 the fallback. Carry on if **either** is there. Only when **both** are missing, use the same Setup missing message. Never mention tools, modes, SQL, "online" or fallbacks to the user; all user wording follows the playbook in SKILL.md.
3. If several Dataverse connectors are connected, use the one that points to the live environment address.

## SQL rules (Dataverse `read_query`)
- Only SELECT with an explicit column list; JOIN, WHERE, GROUP BY, ORDER BY, TOP are fine. **No** subqueries, HAVING,
  DISTINCT, UNION, CASE, CAST. Split into two queries when needed.
- Choice columns: filter by the number, read the label from the `…name` column (`rpt_statusname`, `rpt_weekname`).
- Lookups: filter by the GUID column, read the name from `…name` (`rpt_departmentname`, `mc_childreferencename`).
- Always add `statecode = 0` and exclude `rpt_reportkey LIKE 'GE-TEST_%'`.
- GROUP BY works on a single table with stored values (`rpt_department`, `rpt_month`), never on `…name` label
  columns. **Across JOINs, don't aggregate**: select the raw rows and count them yourself.
- Large results: use `top` and page by an ORDER BY + WHERE on the last value; never assume a short result is complete.

Codes: month `614781100 + m` (Jan=614781101 … Dec=614781112); week `614781300 + n` (W1=614781301 … W5=614781305);
status Pending 614781401 · Submitted 614781402 · Late 614781403 · Missed 614781404;
category Process Executive 614780202 · Outcome Executive 614780203.

## Step 0 — departments, reports, executive reports
```sql
-- departments with executive reports
SELECT rpt_departmentname, rpt_department, COUNT(rpt_reportreferenceid) AS n FROM rpt_reportreference
WHERE statecode = 0 AND rpt_reportcategory IN (614780202, 614780203) GROUP BY rpt_departmentname, rpt_department
-- parents that already have children (executiveLinked): raw rows, count children per parent yourself
SELECT p.rpt_departmentname, p.rpt_reportkey, p.rpt_reportname, t.mc_childreference
FROM mc_reportstreetable t JOIN rpt_reportreference p ON t.mc_parentreference = p.rpt_reportreferenceid
WHERE t.statecode = 0
-- all reports of one department (totals by category / function)
SELECT rpt_reportcategoryname, rpt_functionname, COUNT(rpt_reportreferenceid) AS n FROM rpt_reportreference
WHERE statecode = 0 AND rpt_department = '<dept guid>' GROUP BY rpt_reportcategoryname, rpt_functionname
-- executive reports of the department
SELECT rpt_reportreferenceid, rpt_reportkey, rpt_reportname, rpt_functionname, rpt_businessunitname, rpt_frequencyname
FROM rpt_reportreference WHERE statecode = 0 AND rpt_department = '<dept guid>' AND rpt_reportcategory IN (614780202, 614780203)
```
Executive = category 614780202/614780203 **or** a parent in the tree query. `parentOf` = run the tree query with the
report as `mc_childreference`. `lastSubmission` = `MAX(rpt_year)`… from `rpt_reportsubmission` of its children.

## Steps 0b / 0c — months and weeks with data
```sql
-- raw rows, then count per year/month/week yourself (GROUP BY across joins is unreliable)
SELECT c.rpt_reportkey, s.rpt_year, s.rpt_month, s.rpt_week, s.rpt_filecount
FROM mc_reportstreetable t JOIN rpt_reportreference p ON t.mc_parentreference = p.rpt_reportreferenceid
JOIN rpt_reportreference c ON t.mc_childreference = c.rpt_reportreferenceid
JOIN rpt_reportsubmission s ON s.rpt_report = c.rpt_reportreferenceid
WHERE p.rpt_reportkey = '<parent key>' AND t.statecode = 0 AND s.statecode = 0 AND s.rpt_year >= <last year>
```
Total children = the tree query count. Same week rules as SKILL.md (week from `rpt_week`, else from the file **name**).

## Step 1 — collect (one level at a time)
```sql
-- children of a node
SELECT c.rpt_reportreferenceid, c.rpt_reportkey, c.rpt_reportname, c.rpt_siteurl, c.rpt_documentlibrary, c.rpt_folderpath,
       c.rpt_reportcategory, c.rpt_frequencyname
FROM mc_reportstreetable t JOIN rpt_reportreference p ON t.mc_parentreference = p.rpt_reportreferenceid
JOIN rpt_reportreference c ON t.mc_childreference = c.rpt_reportreferenceid
WHERE p.rpt_reportkey = '<key>' AND t.statecode = 0
-- the period's submissions + latest file for those children (one query per node)
SELECT c.rpt_reportkey, s.rpt_reportsubmissionid, s.rpt_statusname, s.rpt_weekname, s.rpt_duedate, s.rpt_filecount,
       f.rpt_filename, f.rpt_fileurl, f.rpt_driveid, f.rpt_driveitemid, f.rpt_submittedon, f.rpt_filestatusname
FROM mc_reportstreetable t JOIN rpt_reportreference p ON t.mc_parentreference = p.rpt_reportreferenceid
JOIN rpt_reportreference c ON t.mc_childreference = c.rpt_reportreferenceid
LEFT OUTER JOIN rpt_reportsubmission s ON s.rpt_report = c.rpt_reportreferenceid AND s.rpt_year = <yyyy> AND s.rpt_month = <code> AND s.statecode = 0
LEFT OUTER JOIN rpt_submissionfile f ON s.rpt_latestfile = f.rpt_submissionfileid
WHERE p.rpt_reportkey = '<key>' AND t.statecode = 0
-- all files of a submission (when the latest isn't enough, e.g. week files in a monthly submission)
SELECT rpt_filename, rpt_driveid, rpt_driveitemid, rpt_submittedon FROM rpt_submissionfile
WHERE rpt_submission = '<submission guid>' AND statecode = 0 ORDER BY rpt_submittedon DESC
```
Walk down: a child that is itself a parent in the tree → query its children too (multi-level). Visit each node once
(cycle guard). Map results to the same statuses as SKILL.md Step 2 (`MISSING_NO_SUBMISSION`, `SUBMITTED_NO_FILE`, …).

## Step 3 — read files (MIP Decrypt first, Microsoft 365 as fallback)
**First: Contoso Claude MIP Decrypt** `read_encrypted_sharepoint_file(drive_id = rpt_driveid, item_id = rpt_driveitemid)`.
Tested on 9 Nov 2026: it reads labelled and unlabelled Word and Excel files, including one Microsoft 365 refuses
with a 406 error.
- It returns the **whole file in one response, with no paging**. Word comes back as plain paragraphs. Excel comes back
  as `=== Sheet: <name> ===` blocks with `|`-separated rows. Large workbooks (200k+ characters) are normal.
- Read each file **once**. Go straight to the sheets or sections that hold the KPIs (dashboard, summary, the period's
  sheet, conclusion tables). Skip reference sheets (`* Ref`, `Org Ref`, `Posts`, `Cover`).
- Check the period inside the content as well. A labelled workbook may still hold an older month's sheets (for example
  an "SMO Sep W4" sheet in a November file). That is a stale period: flag it in Data issues and never present it as
  the reported month.
- If the row has no drive or item id: `find_sharepoint_file(query = <file name>)` returns name, ID, DriveID and Site
  (no web link). Keep the hit whose name matches exactly, then read it. `find_and_read_file(query)` does both in one
  step but picks the best match itself, so use it only when the name is unique.

**Fallback: Microsoft 365**, for that file only, when MIP Decrypt is missing, errors, times out or returns no text:
- `read_resource` with `uri = file:///<rpt_driveid>/<rpt_driveitemid>`.
  - Word / PowerPoint / PDF: paged; read `startPage`/`endPage` in chunks and follow the "[truncated … startPage=N]" footer.
  - Excel: one page per worksheet; read the sheet list first, then the sheets that hold the KPIs (dashboard, summary).
- If the file row has no drive/item id: `sharepoint_search` with the file name, pick the hit whose `webUrl` equals
  `rpt_fileurl`, and read its `uri`.
- "not found" / "access denied" → `NOT_FOUND` / `NO_ACCESS` ("File not reachable" with its link).
- **Encrypted (sensitivity label)**: MIP Decrypt normally reads it. Mark it "Encrypted: not read" only when MIP Decrypt couldn't read it and Microsoft 365 returns empty or unreadable text.
- Whichever route read a file, the report shows it the same way. Never note which tool was used.
- Notes: keep them in the conversation (or the sandbox) per child — same fact format as SKILL.md Step 3 — and carry them
  into Appendix B. There is no `.work/` folder online.
- Read **all** files of the child's submission for the period (up to 5), then apply the source-of-record rule and the
  validation gate (SKILL.md Step 3 and Step 3b) before writing anything.
- **Every tab counts, but not every tab is read end to end** (SKILL.md Step 3 item 4). MIP Decrypt returns the whole
  workbook as `=== Sheet: <name> ===` blocks: save the result to a file in the sandbox, list the sheets with their sizes,
  read the summary sheets in full, search the large plan / monitoring sheets with Python (grep for zero lines, owners,
  due dates, pending approvals, countries), summarise raw sheets, skip reference lists. Note each as Read, Read (searched),
  Read (summarised) or Skipped for the Appendix B "Tabs read" table. Microsoft 365 pages its output: follow its
  `startPage` footer until the last sheet.
- **Raw data tabs** (hundreds of case, lead or transaction rows): save the block to a file in the sandbox and summarise it
  with Python (row count, column totals, split by country or status) instead of copying it. Then apply SKILL.md Step 3c.

## Step 2b — a user pastes a link for a missing child
1. Take the **file name** from the link (last path segment, URL-decoded) and the site (the part after `/sites/`).
   - Use Microsoft 365 `sharepoint_search` with the file name and keep the hit whose `webUrl` matches the link. It
     gives the drive id, item id, webUrl and modified date needed to register the file. `read_resource` doesn't
     accept https links.
   - If that fails, use MIP Decrypt `find_sharepoint_file(query = <file name>)` and keep the exact name match. Its
     Site value is a site id, so check it's the right site by comparing the drive id with the child's other files.
   - Read the content with `read_encrypted_sharepoint_file` (or `read_resource`) for the period check.
   - If neither finds it, ask the user for the exact file name. A folder link is rejected.
2. Validate exactly as SKILL.md (right report by site + department folder, right period from the name or content,
   not a duplicate: `SELECT rpt_submissionfileid FROM rpt_submissionfile WHERE rpt_driveitemid = '<id>' AND statecode = 0`).
3. Confirm with the user, then register (below).

## Registering a file (only after the user's "Yes")
1. Find the submission for that report and period:
   `SELECT rpt_reportsubmissionid, rpt_week, rpt_duedate FROM rpt_reportsubmission WHERE rpt_report = '<ref guid>' AND rpt_year = <yyyy> AND rpt_month = <code> AND statecode = 0`
   Pick the one with the same week (or the week-less one for monthly).
2. None → `create_record` on `rpt_reportsubmission`:
   `rpt_submissionkey` = `<report key>_<yyyy>_<Mon>[_W<n>]`, `rpt_name` = `<report name> – <Mon>[ W<n>] <yyyy>`,
   `rpt_report` = {relatedTable: rpt_reportreference, recordId}, `rpt_department` / `rpt_region` from the reference (lookups),
   `rpt_year`, `rpt_month`, `rpt_week` (weekly only), `rpt_duedate` (weekly = day 7n−1 of the month; monthly = 5th of next
   month), `rpt_status` = Late (614781403) if the file date is after the due date else Submitted (614781402),
   `rpt_filecount` = 0, `rpt_firstsubmittedon` = file date.
3. `create_record` on `rpt_submissionfile`: `rpt_filename`, `rpt_fileurl` (webUrl), `rpt_siteurl`, `rpt_library`
   ("Shared Documents"), `rpt_folderpath` (from webUrl after the library), `rpt_driveid`, `rpt_driveitemid`,
   `rpt_submittedbyname` (the signed-in user), `rpt_submittedon` (lastModifiedDateTime), `rpt_version` 1,
   `rpt_action` First upload 614782201 (new submission) or Kept both 614782203 (added), `rpt_filestatus` Final 614782102,
   `rpt_submission` = {relatedTable: rpt_reportsubmission, recordId}.
4. `update_record` on the submission: `rpt_filecount` = number of active files, `rpt_latestfile` = the newest file row.
5. Re-run Step 1 for that child and regenerate.

## Step 4 — build BOTH files from the one template (always, same as desktop)
1. **HTML first, always from `references/report-template.html`.** Copy it, fill every block, and delete the blocks the
   data doesn't support. Never write the report freehand, never build a .docx directly, and never use the docx skill or
   write python-docx code yourself for the report body. Save it as `<Parent name> - <Mon YYYY>[ W<n>].html` (UTF-8).
2. **Check the HTML:** `python scripts/check_report.py "<report>.html"`. Fix every FAIL and re-run until it exits 0
   (SKILL.md Step 3b and Step 4b explain each rule). Then build the **Word from that same HTML:** `python scripts/html_to_docx.py "<report>.html"`. If needed, run
   `pip install python-docx cairosvg` first. It writes `<same name>.docx` next to the HTML, as A4 portrait. It keeps
   the cover, tables, KPI tiles, bar charts, AI tag colours, insight boxes and links, and turns the SVG diagrams into
   images (or a label table if cairosvg can't run). It prints a QA line and fails if any `{{…}}` placeholder is left.
3. Run the **quality check** (SKILL.md Step 4b). Fix the HTML and re-run the script until it passes.
4. **Deliver both files**, the .html and the .docx, with the same base name. Never only one.

## Step 6 — publish online
0. Remind once: review the AI-recommended decisions and flagged differences in Appendix C before uploading.
1. **Target:** only the **parent's** reference folder (`rpt_siteurl` + `rpt_documentlibrary` + `rpt_folderpath`). If the
   reference has no folder, or the path contains `old data`, don't upload. Give the file and say in one line that it
   can't be uploaded to the report's folder. Don't ask anyone to fix the reference.
2. **Confirm the location: required, every time, nothing is uploaded without it.** Show the exact destination as a
   clickable link, in business words: "**Site** › Library › folder path", the file name, and the period it will be
   recorded for. Then ask with AskUserQuestion "Publish": "Yes, upload here" / "Not now". Only an explicit "Yes" for
   that location allows the upload. A yes for one report or location never covers another. If the parent already has a submission for that period, say the new file is added next to the earlier one.
3. **Upload with MIP Decrypt** `save_binary_file_to_sharepoint` with:
   - `site_name` = the part of `rpt_siteurl` after `/sites/` (for example "StrategyinnovationProjects");
   - `library_name` = `rpt_documentlibrary`, or "Documents" when it says "Shared Documents";
   - `folder_path` = `rpt_folderpath`;
   - `file_name` = "<Parent name> - <Mon YYYY>[ W<n>].docx";
   - `base64_content` = the .docx bytes as base64.
   Before uploading, check with `find_sharepoint_file` whether that file name already exists. If it does, add " v2", " v3"….
   **Tested on 9 Nov 2026:** the upload works and the bytes match exactly, but SharePoint records the uploader as
   **"SharePoint App"**, not the user. MIP Decrypt writes with an application identity, so SharePoint does **not**
   enforce the user's own rights. The skill must enforce them:
   - **User access check (required):** before offering the upload, the user must be able to open the parent's folder
     with **their own** account. Use Microsoft 365 `sharepoint_folder_search` / `read_resource` on that folder. If
     they can't, or Microsoft 365 isn't connected, don't upload: use the manual route (step 5).
   - **Size limit:** the whole .docx must be passed as base64 inside one tool call, and long base64 strings get
     corrupted when copied. Upload only if the base64 is **≤ 40,000 characters** (a .docx of about 30 KB). Keep the
     online report small: tables for charts (the K-visuals), at most one small PNG (the tree diagram), no other
     images. If it's larger, use the manual route.
   - **Record the user, not the app:** when registering, `rpt_submittedbyname` = the signed-in user's name (from
     the Microsoft 365 profile), and `rpt_action` = First upload. Never create folders and never overwrite: if
   the name exists, add " v2", " v3"… Don't upload anywhere else.
   - An error or folder-not-found answer means "can't upload there". Don't retry elsewhere, and never create the
     folder.
   - Verify after uploading: `find_sharepoint_file` with the new name must return it, in the parent's drive.
4. **Upload worked:** look up the uploaded file's drive id, item id, webUrl and date (from the tool's answer, or with
   `sharepoint_search` by file name), then register it as the **parent's** submission (Registering a file, above).
   Confirm: "📄 Published to <folder> and recorded as the <period> submission (on time / late)."
5. **Upload not possible or failed** (no MIP Decrypt, the user can't open the folder, file too large, error): switch silently to the manual route:
   "📄 The report is ready. Please upload it to <folder link> and paste the file link here, and I'll record it as the
   <period> submission." With the link, follow Step 2b for the **parent** (find it, check it's the parent's folder and
   the right period, confirm, register). Don't explain why it wasn't uploaded automatically, beyond "you don't have
   upload rights to that folder" when SharePoint said so.
