# 🧰 Dataverse Migration Skills

Five focused skills I used to move a **SharePoint & Teams governance model** (21 Dataverse tables: channel plans, folders, report references, submissions, site information) from a staging environment to Live. They were used safely, one department at a time, and every change was logged.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skills-D97757)
![Dataverse](https://img.shields.io/badge/Dataverse-Web%20API-0B556A)
![Python](https://img.shields.io/badge/Python-scripts-3776AB?logo=python&logoColor=white)

---

## How they fit together

```mermaid
flowchart TB
    RULES[🛡️ dataverse-migration-rules<br/>loaded FIRST by every other skill]
    RULES --> P[🔁 live-team-patch<br/>mirror one department<br/>staging → Live]
    RULES --> U[📥 report-structure-upload<br/>new structure Excel →<br/>report rows]
    RULES --> Q[🔍 reports-data-quality<br/>blockers → dashboard + Excel]
    RULES --> I[🖼️ site-hero-images<br/>banner per department site]
    U --> P
    P --> Q
```

| Skill | One-line purpose | README |
|---|---|---|
| `dataverse-migration-rules` | Standing rules, environments, backups and change log for any read or write | [Open](dataverse-migration-rules/README.md) |
| `live-team-patch` | Mirror one department's data from staging to Live | [Open](live-team-patch/README.md) |
| `report-structure-upload` | Turn a department's new structure file into report-reference rows | [Open](report-structure-upload/README.md) |
| `reports-data-quality` | Find the blanks that block the reporting cycle and refresh the dashboard | [Open](reports-data-quality/README.md) |
| `site-hero-images` | Set the homepage banner of every department site through Dataverse | [Open](site-hero-images/README.md) |

## The common safety pattern

```mermaid
flowchart LR
    D[Dry run<br/>read-only] --> S[Show counts &<br/>lists in Excel] --> A{User says yes?}
    A -->|no| X[Stop]
    A -->|yes| B[Back up<br/>JSON of every column] --> W[Write<br/>guarded to 21 tables] --> V[Verify counts] --> L[Change log<br/>Excel]
    L -.-> RB[Rollback script<br/>from the backup]
```

---

[← Back to all skills](../../README.md) · **Nourhan Aly El-Deweek** · [LinkedIn](https://www.linkedin.com/in/nourhan-aly-el-deweek-09853a221)
