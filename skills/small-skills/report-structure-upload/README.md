# 📥 Report Structure Upload

**A department sends its new folder and report structure in Excel. This skill turns it into report-reference rows in Dataverse.** It reuses each report's existing metadata, places it in the right channel and folder, and shows a review workbook before anything is written.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Excel](https://img.shields.io/badge/Excel-draft%20workbook-217346?logo=microsoftexcel&logoColor=white)
![Dataverse](https://img.shields.io/badge/Dataverse-report%20reference-0B556A)

---

## Mapping logic

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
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
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class ROW,LOC c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class Q,KEY c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class FOLD,DRAFT c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class M c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class META c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class CAL c5
    classDef c6 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class NU c6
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
