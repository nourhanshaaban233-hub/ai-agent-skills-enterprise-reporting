# Enterprise Architecture project: process rules

Server: `http://your-ado-server/DefaultCollection` (Azure DevOps Server, on-premises, Windows sign-in).
Project: `Enterprise Architecture`, team `Enterprise Architecture`, custom process template **EA** (Scrum-based).
REST API version used: `5.0`.

## Hierarchy

Epic (project) > Feature (phase: one of Project Hub's 8 phases, see team.json) > Product Backlog Item ("backlog item" = milestone) > Task.
There is no "User Story" type; the story level is the Product Backlog Item (PBI).
Parent links use `System.LinkTypes.Hierarchy-Reverse` with the parent's full URL
`http://your-ado-server/DefaultCollection/_apis/wit/workItems/<id>` (a bare id is rejected: "Linking to a work item
requires the full url").

## Required fields and allowed values

| Type | Required (server enforced) | Notes |
|---|---|---|
| Epic | Title, Priority (1-4), Value Area | Start Date / Target Date optional |
| Feature | Title, Value Area | Custom fields: Teams Post, Product_Link |
| Product Backlog Item | Title, Priority, Value Area, **Standared weight** (`Custom.Standaredweight`: 0,1,2,3,5,8,13,21 - spelled this way), **Planned Start Date** (`Custom.PlannedStartDate`), **Planned End Date** (`Custom.PlannedEndDate`) | Requested By, Teams Post Link, Product Link optional |
| Task | Title, **Activity** | Due Date `Microsoft.VSTS.Scheduling.DueDate`, Original Estimate, Completed Work, Remaining Work, Quality Of Work (0-10), Documentation Wiki Link |

Value Area: `Business` or `Architectural`. Priority default 2.
Activity values: Analysis, Data Preparation, Deployment, Design, Development & Documentation, Implementation,
Leave Permession, Meeting, Requirements, Support, Testing, Validation.

## States

| Type | States | Allowed when creating | Extra rules |
|---|---|---|---|
| Epic | New, In Progress, Done, Removed | **New only** | create as New, then move |
| Feature | New, In Progress, Suspended, Done, Removed | any | - |
| Product Backlog Item | New, Approved, Committed, Done, Removed | any | - |
| Task | To Do, In Progress, Done, Removed | **To Do only** | **Done requires Original Estimate, Completed Work and Due Date** |

So a Task that is already finished is created as To Do with its hours and due date, then patched to Done.

## Behaviour of the server to know about

- **Auto-assignment:** a Task created without Assigned To is assigned to the person who created it. If the work
  really has no owner, clear it afterwards (`update -AssignedTo none`) and tell the user.
- **Parent state roll-up:** the server can move a parent when its children change (a PBI with a Task in progress
  becomes Committed; when all Tasks are Done the PBI can become Done, and so on up). Report such differences;
  they are usually correct for the data.
- **Sprints:** weekly sprints named like `OCT Sprint 1`, `NOV Sprint 3`, Sunday to Thursday (Friday and Saturday
  are off). Team working days are Sunday-Thursday. A date belongs to the sprint whose week (Sunday-Saturday) it
  falls in. Creating or editing sprints needs "Create child nodes" / "Edit this node" on the project iterations,
  which most members do not have; moving items into existing sprints needs only normal edit rights.
- **Deleting** a work item (`DELETE _apis/wit/workitems/<id>`) moves it to the Recycle Bin; only project
  administrators can destroy it permanently. Children are not deleted with the parent.
- **validateOnly=true** on create runs every server rule without saving. It cannot test state changes on items
  that do not exist yet, nor parent links to items that do not exist yet.

## PowerShell pitfalls (Windows PowerShell 5.1)

- Variable names are case-insensitive: `$P` and `$p`, `$T` and `$t` are the same variable. Never reuse a
  collection name as a loop variable.
- `$pid` is a read-only automatic variable; do not use it as a parameter name.
- Functions return everything they output: print messages with `Write-Host`, return only the value.
- Send JSON bodies as UTF-8 bytes (`[Text.Encoding]::UTF8.GetBytes(...)`), content type
  `application/json-patch+json` for work item create/update.
- `py -I` (isolated mode) ignores `PYTHONIOENCODING`; scripts call `sys.stdout.reconfigure(encoding='utf-8')`.
