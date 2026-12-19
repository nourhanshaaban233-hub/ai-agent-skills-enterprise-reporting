# 🔍 Reports Data Quality

**Find every report that will break the reporting cycle before month end.** This read-only skill re-runs the checks on Live and refreshes a dashboard and an Excel workbook (Summary / Issue rows / Per report).

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Read only](https://img.shields.io/badge/Mode-read--only-2E7D32)
![Dashboard](https://img.shields.io/badge/Output-Dashboard%20%2B%20Excel-2C62A0)

---

## Pipeline

```mermaid
flowchart LR
    LIVE[(Live Dataverse<br/>report reference)] --> CHK[rq_checks.py<br/>~30 checks]
    CHK --> XL[[Excel workbook]]
    CHK --> J[rq_data.json]
    J --> FILES[rq_files.py<br/>summary · checks · issues ·<br/>fill · dept JSON]
    FILES --> DASH[Dashboard<br/>datasets refreshed +<br/>snapshot time updated]
```

## Severity levels

| Level | Examples |
|---|---|
| 🔴 **Blocker** | No frequency · weekly without a due weekday · monthly without a due day · no channel · channel archived · no site URL or library |
| 🟠 **High** | Tracked report with no reviewers · no submitting or receiving position · status not Active |
| 🟡 **Warning** | No category or folder · site URL ≠ channel's site · placeholder names · duplicates in one folder |
| 🔵 **Info** | No region / BU / function · no file-name prefix |

After each run the skill reports the totals and the top blockers, then asks which due-date columns the cycle engine really uses, so fixes go where they matter.

---

[← Back to migration skills](../README.md) · **Nourhan Aly El-Deweek**
