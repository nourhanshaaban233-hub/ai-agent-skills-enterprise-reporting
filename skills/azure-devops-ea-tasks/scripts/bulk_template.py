"""Bulk changes template for ado.ps1 (Excel) and its converter to CSV.

  py -I bulk_template.py make  <out.xlsx>              # create an empty template with dropdowns
  py -I bulk_template.py tocsv <filled.xlsx> <out.csv> # convert the filled 'Changes' sheet for: ado.ps1 bulk -File <out.csv>
Standard library + openpyxl only.
"""
import csv, json, sys
from pathlib import Path
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font, PatternFill, Alignment
from openpyxl.worksheet.datavalidation import DataValidation

COLS = ["Action", "Id", "Type", "Parent", "Title", "State", "AssignedTo", "Activity", "Start", "Due", "Hours", "LogDate", "Estimate",
        "Remaining", "Sprint", "Weight", "Priority", "Description", "Comment", "Link", "LinkName", "Set", "Tag"]
ACTIONS = ["Add", "Update", "LogHours", "State", "Close", "Move", "Reassign", "Delete"]
TYPES = ["Task", "PBI", "Feature", "Epic"]
STATES = ["To Do", "In Progress", "Done", "New", "Approved", "Committed"]
ACTIVITIES = ["Analysis", "Data Preparation", "Deployment", "Design", "Development & Documentation", "Implementation", "Leave Permession",
              "Meeting", "Requirements", "Support", "Testing", "Validation"]
HELP = [
    ("One row = one change", "Fill the 'Changes' sheet. Each row is one change; mix single and bulk freely. Rows run top to bottom."),
    ("Add", "New item. Needs Type, Title and Parent. Task: Activity (+ Due and Hours if already Done). Backlog item (milestone): Due (planned end), Start optional. Feature: Title must be one of the 8 phases."),
    ("Update", "Change any filled column on Id (several ids: '68811, 68812'). Empty columns are left as they are."),
    ("LogHours", "Id + Hours = the hours worked that day; they are ADDED to Completed Work (daily progress on the same task). LogDate = the day worked (default today). Remaining Work is recalculated from the Original Estimate. Policy: at least 4 h logged per working day (Sun-Thu)."),
    ("Estimate", "Original Estimate = the total hours the task should take. Set it when adding the task (column Estimate); change it only if the plan changes."),
    ("State / Close", "Id + State (Close = Done; Hours on a Close row are added as the last day's work). A Done task needs hours and a due date."),
    ("Optional", "Comment (added to the Discussion), Link + LinkName (deliverable, document, Teams post), Set = optional fields, e.g. 'Wiki=https://..' (task), 'ProductLink=..; RequestedBy=Name; Acceptance=..' (milestone)."),
    ("Move", "Id + Parent: new parent (Task -> backlog item, backlog item -> phase Feature, Feature -> Epic)."),
    ("Reassign", "Id + AssignedTo. Juniors and mid-levels own Tasks only: a backlog item, phase or project given to them goes to their senior."),
    ("Delete", "Id. Goes to the Recycle Bin (restorable). Juniors and mid-levels can only change or delete their own tasks."),
    ("Titles", "Backlog item = milestone (a deliverable or result: 'MCP server added'). Task = action ('Restart the MCP services'). Different from its backlog item."),
    ("Run", "Tell Claude 'run my bulk sheet'. It converts the sheet, shows a server-checked preview, and applies only after your yes. Every change can be undone."),
]


def dropdown_lists(parent_titles=None, assignees=None):
    ref = Path(__file__).parent.parent / "references"
    team = json.load(open(ref / "team.json", encoding="utf-8"))
    sprints = []
    if (ref / "sprints.txt").exists():
        rows = [l.strip().split("|") for l in open(ref / "sprints.txt", encoding="utf-8-sig") if l.strip()]
        sprints = [n for n, tf in rows if tf in ("current", "future")] + [n for n, tf in reversed(rows) if tf == "past"]
    lists = {
        "Action": ACTIONS, "Type": TYPES, "State": STATES, "Activity": ACTIVITIES,
        "AssignedTo": assignees or (["me"] + sorted(p["name"] for p in team["people"])),
        "Priority": ["1", "2", "3", "4"], "Weight": ["0", "1", "2", "3", "5", "8", "13", "21"],
        "Sprint": ["auto", "none"] + sprints,
        "LinkName": ["Deliverable", "Design doc", "Report", "Dashboard", "Teams post", "Wiki page", "Product link", "SharePoint folder"],
        "Set": ["Wiki=https://", "Quality=8", "Blocked=Yes", "Blocked=No", "Remaining=0", "ProductLink=https://", "TeamsPost=https://",
                "RequestedBy=", "Acceptance=", "Effort=", "BusinessValue="],
        "Tag": ["Data Solution", "SharePoint Administration", "NM team", "Med team", "BD team", "On-Hold",
                "Data Solution; NM team", "Data Solution; Med team", "Data Solution; BD team",
                "SharePoint Administration; NM team", "SharePoint Administration; Med team", "SharePoint Administration; BD team"],
    }
    if parent_titles:
        lists["Parent"] = sorted(parent_titles)
    return lists


STRICT = {"Action", "Type", "State", "Activity", "Priority", "Weight"}   # only values from the list; the others also accept typing


def apply_dropdowns(wb, sh, nrows=1000, parent_titles=None, assignees=None):
    """Adds a dropdown to every column that has a fixed set of values, plus date and hour checks."""
    lists = dropdown_lists(parent_titles, assignees)
    if "Lists" in wb.sheetnames:
        lw = wb["Lists"]
    else:
        lw = wb.create_sheet("Lists"); lw.sheet_state = "hidden"
    header = [c.value for c in sh[1]]
    start = lw.max_column + 1 if lw.max_row > 1 or lw["A1"].value else 1
    from openpyxl.utils import get_column_letter as L
    for k, vals in lists.items():
        if k not in header:
            continue
        j = start; start += 1
        lw.cell(1, j, f"{sh.title}:{k}")
        for i, v in enumerate(vals, 2):
            lw.cell(i, j, v)
        ci = L(header.index(k) + 1)
        dv = DataValidation(type="list", formula1=f"=Lists!${L(j)}$2:${L(j)}${len(vals) + 1}", allow_blank=True,
                            showErrorMessage=k in STRICT, errorTitle="Not in the list", error=f"Pick a {k} from the list.",
                            showInputMessage=True, promptTitle=k, prompt="Pick from the list" + ("" if k in STRICT else " or type your own"))
        sh.add_data_validation(dv); dv.add(f"{ci}2:{ci}{nrows}")
    for k in ("Hours", "Estimate", "Remaining"):
        if k in header:
            ci = L(header.index(k) + 1)
            dv = DataValidation(type="decimal", operator="between", formula1="0", formula2="24", allow_blank=True, showErrorMessage=True, error="Hours between 0 and 24.")
            sh.add_data_validation(dv); dv.add(f"{ci}2:{ci}{nrows}")
    for k in ("Start", "Due", "LogDate"):
        if k in header:
            ci = L(header.index(k) + 1)
            dv = DataValidation(type="date", operator="greaterThan", formula1="DATE(2025,1,1)", allow_blank=True, showErrorMessage=True, error="Enter a date (yyyy-mm-dd).")
            sh.add_data_validation(dv); dv.add(f"{ci}2:{ci}{nrows}")
            for r in range(2, nrows + 1):
                sh[f"{ci}{r}"].number_format = "yyyy-mm-dd"


def make(out):
    wb = Workbook()
    ws = wb.active
    ws.title = "How to use"
    ws.append(["Topic", "Explanation"])
    for c in ws[1]:
        c.font, c.fill = Font(bold=True, color="FFFFFF"), PatternFill("solid", fgColor="5B7F9E")
    for h in HELP:
        ws.append(list(h))
    ws.column_dimensions["A"].width, ws.column_dimensions["B"].width = 18, 140
    for row in ws.iter_rows(min_row=2):
        row[1].alignment = Alignment(wrap_text=True, vertical="top")
    phases = json.load(open(Path(__file__).parent.parent / "references" / "team.json", encoding="utf-8"))["phases"]
    ws.append([])
    ws.append(["Phases (Feature titles)", " | ".join(phases)])

    ch = wb.create_sheet("Changes")
    ch.append(COLS)
    for c in ch[1]:
        c.font, c.fill = Font(bold=True, color="FFFFFF"), PatternFill("solid", fgColor="5B7F9E")
    widths = [11, 14, 9, 9, 50, 12, 22, 26, 12, 12, 8, 12, 9, 10, 14, 8, 8, 50, 40, 30, 16, 40, 16]
    for i, w in enumerate(widths):
        ch.column_dimensions[chr(65 + i)].width = w
    ch.freeze_panes = "A2"
    apply_dropdowns(wb, ch)
    ex = [{"Action": "LogHours", "Id": "68811", "Hours": 4, "LogDate": "2026-11-25", "Comment": "First part built"},
          {"Action": "Add", "Type": "Task", "Parent": "68805", "Title": "Check the site navigation", "AssignedTo": "me", "Activity": "Validation",
           "Due": "2026-11-26", "Estimate": 12, "Set": "Wiki=https://wiki/page"}]
    for e in ex:
        ch.append([e.get(c, "") for c in COLS])
    for r in (2, 3):
        for c in ch[r]:
            c.font = Font(italic=True, color="888888")
    ch.cell(2, len(COLS) + 2, "<- examples: delete these two rows before use")
    wb.save(out)
    print("Template saved:", out)


def tocsv(src, out, sheet="Changes"):
    wb = load_workbook(src, data_only=True)
    if sheet not in wb.sheetnames:
        raise SystemExit(f"Sheet '{sheet}' not found. Sheets: {', '.join(wb.sheetnames)}")
    ws = wb[sheet]
    rows = list(ws.iter_rows(values_only=True))
    head = [str(h).strip() if h else "" for h in rows[0]][: len(COLS)]
    n = 0
    with open(out, "w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(COLS)
        for r in rows[1:]:
            d = dict(zip(head, r))
            if not d.get("Action"):
                continue
            vals = []
            for c in COLS:
                v = d.get(c)
                if hasattr(v, "strftime"):
                    v = v.strftime("%Y-%m-%d")
                elif isinstance(v, float) and v.is_integer() and c in ("Id", "Parent", "Weight", "Priority"):
                    v = int(v)
                vals.append("" if v is None else str(v).strip())
            w.writerow(vals)
            n += 1
    print(f"{n} change rows written to {out}")


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "make":
        make(sys.argv[2])
    elif len(sys.argv) >= 4 and sys.argv[1] == "tocsv":
        tocsv(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) >= 5 else "Changes")
    else:
        print(__doc__)
