# 🔍 Reports Data Quality

**Find every report that will break the reporting cycle before month end.** This read-only skill re-runs the checks on Live and refreshes a dashboard and an Excel workbook (Summary / Issue rows / Per report).

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Read only](https://img.shields.io/badge/Mode-read--only-2E7D32)
![Dashboard](https://img.shields.io/badge/Output-Dashboard%20%2B%20Excel-2C62A0)

---

## Pipeline

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    LIVE[(Live Dataverse<br/>report reference)] --> CHK[rq_checks.py<br/>~30 checks]
    CHK --> XL[[Excel workbook]]
    CHK --> J[rq_data.json]
    J --> FILES[rq_files.py<br/>summary · checks · issues ·<br/>fill · dept JSON]
    FILES --> DASH[Dashboard<br/>datasets refreshed +<br/>snapshot time updated]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class LIVE c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class CHK c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class XL c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class J c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class FILES c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class DASH c5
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
