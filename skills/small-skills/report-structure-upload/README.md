# 📥 Report Structure Upload

**A department sends its new folder and report structure in Excel. This skill turns it into report-reference rows in Dataverse.** It reuses each report's existing metadata, places it in the right channel and folder, and shows a review workbook before anything is written.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Excel](https://img.shields.io/badge/Excel-draft%20workbook-217346?logo=microsoftexcel&logoColor=white)
![Dataverse](https://img.shields.io/badge/Dataverse-report%20reference-0B556A)

---

## Mapping logic

```mermaid
flowchart LR
    ROW[Structure row] --> Q{Has an<br/>'Old report name'?}
    Q -->|no| FOLD[It's a folder<br/>→ 'Folders needed' tab<br/>never created]
    Q -->|yes| M{Name in the<br/>report reference?}
    M -->|yes| META[Take metadata from it<br/>frequency · due rule · region ·<br/>BU · reviewers · KPIs]
    M -->|only in the calendar| CAL[Take metadata<br/>from the calendar]
    M -->|neither| NU[Not uploaded tab]
    META & CAL --> LOC[Location from the row<br/>deepest existing folder →<br/>channel → blank]
    LOC --> KEY[Unique key + Uploaded Name]
    KEY --> DRAFT[[Draft workbook for review]]
```

## The review workbook

| Tab | Content |
|---|---|
| How mapping works | The rules above, in plain words |
| Upload sheet | Every report row that will be created |
| Not uploaded | Names found in neither source |
| Folders needed (not created) | Folders the structure expects but that don't exist |
| Old reports to delete | What "replace all" would remove (backed up first) |

Only after the user reviews it: dry run → `--apply` → log → verify, with a rollback script ready.

---

[← Back to migration skills](../README.md) · **Nourhan Aly El-Deweek**
