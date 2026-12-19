# 🧰 Dataverse Migration Skills

Five focused skills I used to move a **SharePoint & Teams governance model** (21 Dataverse tables: channel plans, folders, report references, submissions, site information) from a staging environment to Live. They were used safely, one department at a time, and every change was logged.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skills-D97757)
![Dataverse](https://img.shields.io/badge/Dataverse-Web%20API-0B556A)
![Python](https://img.shields.io/badge/Python-scripts-3776AB?logo=python&logoColor=white)

---

## How they fit together

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart TB
    RULES[🛡️ dataverse-migration-rules<br/>loaded FIRST by every other skill]
    RULES --> P[🔁 live-team-patch<br/>mirror one department<br/>staging → Live]
    RULES --> U[📥 report-structure-upload<br/>new structure Excel →<br/>report rows]
    RULES --> Q[🔍 reports-data-quality<br/>blockers → dashboard + Excel]
    RULES --> I[🖼️ site-hero-images<br/>banner per department site]
    U --> P
    P --> Q
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class RULES c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class P c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class U c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class Q c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class I c4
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
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    D[Dry run<br/>read-only] --> S[Show counts &<br/>lists in Excel] --> A{User says yes?}
    A -->|no| X[Stop]
    A -->|yes| B[Back up<br/>JSON of every column] --> W[Write<br/>guarded to 21 tables] --> V[Verify counts] --> L[Change log<br/>Excel]
    L -.-> RB[Rollback script<br/>from the backup]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class D,L c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class S,RB c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class A c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class X c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class B c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class W c5
    classDef c6 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class V c6
```

---

[← Back to all skills](../../README.md) · **Nourhan Aly El-Deweek** · [LinkedIn](https://www.linkedin.com/in/nourhan-aly-el-deweek-09853a221)
