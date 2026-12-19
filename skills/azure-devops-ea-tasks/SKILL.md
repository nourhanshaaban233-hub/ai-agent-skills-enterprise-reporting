---
name: azure-devops-ea-tasks
description: Help every member of the Enterprise Architecture team (seniors, mid-levels, juniors) keep their own work up to date in Azure DevOps Server (http://your-ado-server, project "Enterprise Architecture") - add, update, log hours, close, move, reassign or delete Epics (projects), Features (phases), Backlog items (milestones) and Tasks, one at a time or in bulk from an Excel sheet, with every agreed team rule enforced, a server-checked preview before saving, and undo. Also checks hours against the Repetitive Non-Compliance Policy (4 h per working day), checks data quality, and reports per person, group and sprint. Use whenever someone talks about their tasks, backlog, sprint board, TFS / Azure DevOps / ADO work items, logging hours, "update my tasks", "upload my tasks", "mark these as done", "delete that task", "move to the current sprint", "who is below 4 hours", "am I compliant", "bulk update", even if they do not say "Azure DevOps".
---

# Azure DevOps - Enterprise Architecture tasks (v2)

The team updates its work **directly in Azure DevOps** (the old daily-log sheet is retired). This skill makes that easy for
everyone, single changes or bulk, while enforcing the rules the team agreed. Each week it also posts one update per project
to Project Hub (section 7).

All actions go through `scripts/ado.ps1`. It signs in with the **Windows account of the person running it** (no passwords
or tokens), so each user can only do what their own Azure DevOps permissions allow.

## Setup (once per PC)

- Windows PC on the company network, signed in with your own CONTOSO account (the scripts use it; no passwords).
- Python 3 with openpyxl for the Excel bulk sheets: `py -m pip install openpyxl`.
- Install: unzip into `%USERPROFILE%\.claude\skills\azure-devops-ea-tasks\` (Claude Code) or add the zip as a skill in claude.ai.

## Before anything else

1. **Where you are running.** The server is on the company network (`your-ado-server`, 10.24.105.210).
   With a local shell on a company PC: run the scripts. Without one (e.g. claude.ai in a browser): do not try to reach
   the server; prepare the exact commands or the filled bulk sheet and give them to the user to run.
2. **Who you are.** Run `powershell -ExecutionPolicy Bypass -File scripts/ado.ps1 whoami` first (account and sprints).
   The person's **level and group** come from `references/team.json`.
3. **Read `references/ea-process.md`** before creating or closing items (server-enforced fields and states).

## The agreed rules (the script enforces them; explain them when they block something)

| Rule | What it means |
|---|---|
| **Structure** | Epic = **project** > Feature = **phase** > Backlog item = **milestone** > Task = **task**. A Task goes under a backlog item, a backlog item under a phase, a phase under an Epic. |
| **Phases** | A Feature title must be one of Project Hub's 8 phases: 1. Project Initiation & Planning, 2. Business Analysis & Requirements, 3. Design (Data & UX), 4. Data Foundation, 5. System Development, 6. Testing & Validation, 7. Deployment & Go-Live, 8. Project Closure & Support. Pick the phase from the work (requirements -> 2, data prep -> 4, building -> 5, testing/validation -> 6, deploy/handover/training -> 7, support/fixes -> 8, meetings/kick-off -> 1). An exception needs a senior (`-AllowCustom`). |
| **Titles** | Backlog item = a deliverable or result ("MCP server added", "HR navigation created"). Task = an action ("Restart the MCP services"), different from its backlog item. Repeated daily tasks keep a date suffix "(14 Oct)". Plain characters, no HTML codes. |
| **Who owns what** | Juniors and mid-levels own **Tasks only**. Epics, phases and backlog items are owned by the **group senior** (`team.json`); the script routes them automatically. Seniors may also own tasks they do directly. |
| **Who may change what** | Juniors and mid-levels add Tasks and change / log hours on / delete **their own tasks**. Seniors and the manager can change anything. |
| **Dates** | Planned: Task **Due Date**; backlog item **Planned Start / Planned End**. Actual: Activated / Closed are set by Azure when the state changes. Open work past its planned date is "delayed". |
| **Hours** | Original Estimate = planned total; Completed Work grows with daily `-Log` entries (each dated in the task history). Policy: at least **4 h logged per working day (Sun-Thu)**. A Done task needs hours and a due date. |
| **Evidence** | A Task cannot be closed (Done) without an evidence link to the deliverable: `-Link "https://..." -LinkName "..."` (document, Teams post, screenshot, file) or `-Set "Wiki=https://..."`. A link already on the task counts. Ask the user for the link; never invent one. Checked from 7 Dec 2026. |
| **Quality of Work** | Seniors rate each closed task in their group 0-10 (`update -Id <id> -Set "Quality=8"`). When a senior or the manager runs `whoami`, or closes tasks, the script alerts the closed tasks still without a score; `check` lists them all. Show the alert to the senior and offer to set the scores they give. |
| **Weekly planning** | Sunday: plan the sprint's tasks with estimates of at least 5 h per working day (70% of 8 h). Each working day: add at least 3 h of new tasks from that day's work. The EA Team Monitor shows both by planned dates. |
| **Safety** | Every change: preview (server `validateOnly`) -> user says yes -> `-Apply`. Every applied change is logged (`Documents\AzureDevOps-EA-changes.csv`) and journaled for undo (`Documents\AzureDevOps-EA-undo.jsonl`). |

Never invent facts: hours, dates, owners and states come from the user. If something required is missing, ask.
Never ask for or type passwords; actions that need more rights go to an admin (suggest `runas /netonly`, where the admin
types their own password).

## 1. Single changes

`powershell -ExecutionPolicy Bypass -File scripts/ado.ps1 <command> [options] [-Apply]`

| Goal | Command |
|---|---|
| Add a task under a milestone | `add -Type Task -Parent 68805 -Title "Check the site navigation" -AssignedTo me -Activity Validation -Due 2026-11-26 -Estimate 12` |
| Add a finished task | `add ... -State Done -Hours 3 -Due 2026-11-24 [-LogDate 2026-11-24]` |
| Add a milestone under a phase | `add -Type PBI -Parent <phaseId> -Title "Site navigation published" -Due 2026-11-30 [-Start ...] [-Weight 3]` |
| Add a phase / project | `add -Type Feature -Parent <epicId> -Title "5. System Development"` / `add -Type Epic -Title "..."` |
| **Log today's hours** (daily progress) | `update -Id 68811 -Log 8` (adds 8 h to Completed Work) / `-Log 4 -LogDate 2026-11-24` for an earlier day |
| Set or change the estimate | `update -Id 68811 -Estimate 12` |
| Correct the total hours | `update -Id 68811 -Hours 10` (sets Completed Work; the difference is logged on today / `-LogDate`) |
| Change state / close | `update -Id 68811 -State "In Progress"` / `update -Id 68811 -State Done [-Log 4]` |
| Comment / link | `update -Id 68811 -Comment "Waiting for IT" -Link "https://..." -LinkName "Design doc"` |
| Optional fields | `update -Id 68805 -Set "ProductLink=https://..; RequestedBy=[name]; Acceptance=Site live"` |
| Move (new parent) | `update -Id 68805 -Parent <phaseId>` (type-checked) |
| Reassign | `update -Id 68805 -AssignedTo "Mohamed [name]"` (a parent item goes to the senior automatically) |
| Re-plan / sprint | `update -Id 68811 -Due 2026-11-30` / `update -Id 68811 -Sprint "Dec 2"` or `-Sprint auto` |
| Delete (Recycle Bin) | `delete -Id 68420,68421` |

Names: `me`, part of a name in any word order ("Mohamed [name]"), or an account. `-Id` takes several ids.
`-Activity`: Analysis, Data Preparation, Deployment, Design, Development & Documentation, Implementation, Leave Permession,
Meeting, Requirements, Support, Testing, Validation (short forms like "Development", "Docs" work).
`-Description` is plain text; lines `Objective:` / `Delivered:` (with `- ` bullets) / `Result:` use the team template.

**Hours: estimate vs completed (how the team logs work)**
- **Original Estimate** = the total hours the task should take (set once with `-Estimate`; change it only if the plan changes).
- **Completed Work** = hours done so far. Log progress on the same task each day with `-Log <hours>`: the script adds them
  to Completed Work, recalculates **Remaining Work** (estimate - completed), moves a To Do task to In Progress, and writes a
  dated `[hours-log] yyyy-MM-dd +N h` note in the task's history. Example: a 12 h task -> day 1 `-Log 8`, day 2 `-Log 4`, then close.
- Those history notes are the backend log: the compliance check counts each day's hours from them (`-LogDate` for a past day).
- Warn when completed goes above the estimate, and ask for an estimate if the task has none.

**Optional fields: after every change the script lists the empty optional fields - offer them to the user.**
| Type | Optional (`-Set "Name=value; ..."`) |
|---|---|
| Task | Estimate, Remaining, Description, Wiki (documentation link), Quality (0-10), Blocked (Yes/No) |
| Backlog item | Description (Objective / Delivered / Result), Acceptance, ProductLink, TeamsPost, RequestedBy, Effort, BusinessValue |
| Feature (phase) | Start, Target, ProductLink, TeamsPost, Acceptance, Description |
| Epic (project) | Start, Target, Acceptance, BusinessValue, Effort, Description |
Any type: `-Comment` (Discussion) and `-Link` / `-LinkName` (deliverable, document, Teams post...).

## 2. Bulk changes (any mix of add / update / log hours / close / move / reassign / delete)

1. Give the user the template `templates/EA bulk changes template.xlsx` (sheet **Changes**: one row = one change,
   column **Action** = Add, Update, LogHours, State, Close, Move, Reassign, Delete; dropdowns for Type, State, Activity).
   For "close all my tasks in NOV Sprint 4" first `list -Person me -Sprint "NOV Sprint 4" -Type Task` and fill the ids.
2. Convert: `py -I scripts/bulk_template.py tocsv "<filled.xlsx>" "<changes.csv>" ["<sheet name>"]` (default sheet: Changes;
   e.g. "Step 2 - [name]" in a re-upload workbook). **Parent** can be an id or the parent's exact title (a task's milestone title,
   a milestone's phase title); a title must match exactly one item (add a ParentProject column when a phase name repeats).
3. Preview (every row checked on the server, rules applied): `ado.ps1 bulk -File "<changes.csv>"`. Show the result,
   including rows that fail and why. Get a clear yes.
4. Apply: same command with `-Apply`.

## 3. Undo

`ado.ps1 undo -Id 68811` or `ado.ps1 undo -Since 2026-11-24T14:00` (your own changes only; newest first; preview, then `-Apply`).
Created items go back to the Recycle Bin, deleted items are restored, changed fields and parents return to their old values.

## 4. Policy compliance (Repetitive Non-Compliance Policy, HR-approved)

`ado.ps1 compliance [-Month 2026-11] [-Person me|<name>] [-Markdown] [-Out file.csv]`

Counts each person's logged hours per working day and the days **below 4 h**, then shows the policy level reached:
1st day verbal feedback (Scrum Master), 2nd written feedback (OD), 3rd 0.5 day deduction, 4+ 1 day each; and the
escalation for 2 or 3 days repeated over consecutive months. Settings are in `team.json` -> `compliance`
(minimum hours, working days, holidays, what counts). **Show the level reached only: the skill never records or applies a
deduction; HR decides.** Settings marked ASSUMPTION are not confirmed yet; say so when reporting.
For a person: before the weekly submission, run it with `-Person me` and list the days still below 4 h so they can log
missing hours.

## 5. Reports and data-quality check

- `ado.ps1 report [-Person ..] [-Sprint current|..] [-From ..] [-To ..] [-Type Task]` - per person, state, sprint, overdue, unassigned.
- `ado.ps1 list` with the same filters - the items themselves.
- `ado.ps1 check [-Person me] [-Out issues.csv]` - items breaking the rules: parent items owned by a junior/mid, Features
  that are not phases, task titles equal to their milestone, Done tasks without hours, open items past due, items without a parent.

## 6. Dashboards (Azure DevOps > Overview > Dashboards)

- **Manager View** (whole team), **My Tasks** (filtered to the viewer), **Team - NM / Team - Med / Team - BD** (senior view of a group),
  **Sprint View** (any one sprint). Each has an hours & compliance table refreshed every working morning at 8:00.
- **Show another sprint:** `powershell -ExecutionPolicy Bypass -File "<project>\tools\ado-dashboard\build_sprint_view.ps1" -Sprint "NOV Sprint 3"`
  (no -Sprint = current sprint). Azure dashboards have no sprint dropdown, so the Sprint View is re-pointed on request.
- Tags for analysis: `Data Solution` / `SharePoint Administration` (project subcategory), `NM team` / `Med team` / `BD team`,
  `stream: <workstream>`, `On-Hold`. New items: add the subcategory and team tag with `-Tag`.

## 7. Weekly update to Project Hub (one update per project)

Every epic in Azure is a project in Project Hub (`references/hub-projects.json`: epic id -> Project Hub project id and code;
add new projects there). Once a week (Thursday, or Sunday for the past week):

1. Build: `powershell -ExecutionPolicy Bypass -File scripts/weekly_update.ps1 [-From 2026-12-06 -To 2026-12-10] [-Epic "66971,71753"]`
   (read-only). For each epic with activity in the week: milestones reached, tasks done (with who), in progress, delayed,
   hours logged per person, and next week's tasks. Writes `Documents\AzureDevOps-EA-weekly\weekly-update-<from>.md` (preview)
   and `.json` (only epics linked to a Project Hub project; the preview marks the others "NOT IN PROJECT HUB").
2. Show the preview and get a clear yes (the user may drop projects or edit text first).
3. Post: in a browser tab signed in to Project Hub (https://yourorg.crm.dynamics.com; the user signs in themself),
   run `scripts/dv-post-weekly-updates.js` with the JSON in place of `__UPDATES__` - first as a dry run (`false`), then with
   `true`. It adds a row to Project Hub **Updates** (`objectiv_updates`) on each project: Update Title "<code> · <epic> -
   Weekly update | <dates>", Update date, Update Details, Next MVP, Deadline, Link to the Azure epic, plus what Project Hub's
   own "Generate > Weekly" fills: **Leader** (the project's Leader Assigned), **Critical Path** (Yes when the project is
   Delayed, has late tasks or SPI < 0.9, else NO) and a first line "Status: <project status> · Progress X% (planned Y%) ·
   SPI Z · N task(s) past due" read from the project when posting. **Post to Teams is always No.** An update with the same
   title on the project is skipped, so a rerun does not duplicate. Report what was created.
Every new Updates row sends an email + Teams message (flow "Project-Module-New Update"): say how many before posting.
Use this OR Project Hub's own Generate > Weekly button for a project in a week, never both (two updates = double messages).

## Typical requests

- "Log 4 hours on my task 68811 for yesterday" -> `update -Id 68811 -Hours 4 -Due <yesterday>` preview, yes, apply.
- "Add today's work under the Ticket Management milestone" -> find it (`list -Type PBI`), `add -Type Task ...`.
- "Close all my tasks in NOV Sprint 4" -> `list`, fill the bulk sheet (Close), preview, apply.
- "Am I below 4 hours this month?" -> `compliance -Person me`.
- "Who is not compliant in my group?" (senior) -> `compliance`, filter the group.
- "Undo what I just did" -> `undo -Since <time>`.
- "Close my task 79089" -> ask for the evidence link, then `update -Id 79089 -State Done -Link "<url>" -LinkName "<what it is>"`.
- (Senior) "Rate my group's tasks" -> `whoami` shows the alert; `update -Id <id> -Set "Quality=<0-10>"` with the scores they give.
- "Send this week's update to Project Hub" -> section 7: build, preview, yes, dry run, post.
