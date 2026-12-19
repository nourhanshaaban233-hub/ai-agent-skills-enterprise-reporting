# 🗂️ Azure DevOps · EA Team Tasks

**"Log 3 hours on my data-model task", "upload my tasks from this Excel", "who is under 4 hours a day this sprint?"** This skill lets every member of an Enterprise Architecture team manage their Azure DevOps work by chatting. The team's rules are enforced **by script, not by prompt**.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Azure DevOps](https://img.shields.io/badge/Azure%20DevOps%20Server-REST%20API-0078D7)
![PowerShell](https://img.shields.io/badge/PowerShell-ado.ps1-5391FE?logo=powershell&logoColor=white)
![Python](https://img.shields.io/badge/Python-bulk%20template-3776AB?logo=python&logoColor=white)

---

## Work-item model

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart TB
    E[🏔️ Epic<br/>project] --> F[🧩 Feature<br/>phase]
    F --> B[📌 Backlog item<br/>milestone]
    B --> T[✅ Task<br/>hours · evidence link · sprint]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class E c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class F c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class B c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class T c3
```

## Architecture

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    U([Team member]) -->|chat| SK[Claude skill<br/>SKILL.md]
    X[[Excel bulk template<br/>bulk_template.py]] --> SK
    SK --> PS[ado.ps1]
    PS --> R{Rules<br/>Assert-MayChange ·<br/>Test-Evidence ·<br/>title & owner checks}
    R -->|blocked| WHY[Explain the rule<br/>and how to fix it]
    R -->|ok| PRE[Server-checked preview]
    PRE -->|user confirms| ADO[(Azure DevOps Server)]
    ADO --> UNDO[Change log → undo]
    ADO --> REP[Reports · compliance ·<br/>data quality]
    ADO --> WK[weekly_update.ps1 +<br/>dv-post-weekly-updates.js] --> HUB[(Dataverse<br/>Project Hub)]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class U,ADO c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class SK,UNDO c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class X,REP c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class PS,WK c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class R,HUB c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class WHY c5
    classDef c6 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class PRE c6
```

## What it can do

| # | Capability | Detail |
|---|---|---|
| 1 | **Single changes** | `add`, `update`, log hours, close, move sprint, reassign, `delete` |
| 2 | **Bulk changes** | Any mix of the above from one Excel file, previewed first |
| 3 | **Undo** | Every change is logged by `Write-Change`, so it can be reversed |
| 4 | **Policy compliance** | The HR-approved *Repetitive Non-Compliance Policy*: 4 hours logged per working day |
| 5 | **Reports & data quality** | Per person, group and sprint; tasks with no hours, no evidence or no parent |
| 6 | **Dashboards** | Azure DevOps dashboard set-up guidance |
| 7 | **Weekly update** | One update per project posted to the Project Hub in Dataverse |

## Rules the script enforces

- Juniors and mid-levels need their **senior as parent owner** (`Test-ParentOwner`, `Get-SeniorFor`).
- A **Done task needs an evidence link**: a wiki page or a hyperlink (`Test-Evidence`).
- Seniors and the manager are alerted to closed tasks with **no Quality-of-Work score**.
- Titles are checked against the parent and get hints (`Get-TitleHints`). Sprints are resolved from the due date.

## Set up

```powershell
copy references\team.example.json references\team.json   # fill in your team, levels and groups
copy references\hub-projects.example.json references\hub-projects.json
.\scripts\ado.ps1 whoami
```

---

[← Back to all skills](../../README.md) · **Nourhan Aly El-Deweek** · [LinkedIn](https://www.linkedin.com/in/nourhan-aly-el-deweek-09853a221)
