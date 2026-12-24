# 🧠 Executive Report Skill

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="overview-dark.svg">
  <img src="overview-light.svg" width="480" alt="Claude reads the team reports and writes the summary. Excel, Word, PowerPoint and PDF files go in, the AI writes, 14 checks must pass, and one report comes out. 5–20 team reports in each one. 14 checks before you see it.">
</picture>
</p>

Ask for "the Strategy report for October" and the AI assistant builds it: it finds the team reports, reads them, and writes one executive report in Word and as a web page.

- **Problem:** Managers wrote these reports by hand from 5 to 20 team reports. It took days, and numbers were copied with mistakes.
- **What I did:** Built a guided skill for Claude that reads the live files, names its sources, and must pass 14 checks before anyone sees the report.
- **Result:** Reviewers raised 46 points and 40 (87%) were solved. Anything not in the source says so, instead of a guess.

**[Read the skill](skills/executive-report-consolidation-decision-intelligence/SKILL.md)** · **[See the 14 checks](#quality-gate-scriptscheck_reportpy)** · [How it avoids made-up facts](#guard-rails-against-hallucination)

*Claude, Dataverse, SharePoint, Python · Version 1.9.1*

> **Work project.** The logic and structure are real. Company names, addresses, people and data were removed.

---

## Why it exists

Every month, managers wrote executive reports by hand from 5–20 child reports (Excel, Word, PowerPoint, PDF). It took days, numbers were copied with errors, and missing reports were noticed late. This skill makes the process **guided, sourced and checkable**.

## Architecture

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    subgraph SP["📁 SharePoint"]
        F[Child report files<br/>docx · xlsx · pptx · pdf · csv]
    end
    subgraph DV["🗄️ Dataverse · source of truth"]
        R[Report reference] --> T[Report tree<br/>parent ← children]
        R --> S[Submissions<br/>on time / late] --> SF[Submission files]
    end
    subgraph SK["🤖 Skill"]
        C[Choose<br/>dept → report → period]
        G[Collect + fill gaps]
        RD[Read in memory]
        V[Validate · complete ·<br/>analyse]
        W[Write from template]
        Q[check_report.py<br/>14 FAIL · 4 WARN]
    end
    subgraph OUT["📄 Output"]
        H[HTML + Word A4]
        CL[Reviewer checklist]
        PUB[Publish on approval →<br/>parent's submission]
    end
    DV --> C --> G --> RD --> V --> W --> Q --> H --> CL --> PUB
    SP --> RD
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class F c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class R,T,S,SF c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class C,G,RD,V,W,Q c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class H,CL,PUB c3
    style SP fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
    style DV fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
    style SK fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
    style OUT fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
```

## The conversation, step by step

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart TB
    S0[Step 0 · Choose department → report] --> S0b[Month · whole month or week]
    S0b --> S1[Step 1 · Collect from Dataverse<br/>read-only]
    S1 --> S2{Child report<br/>missing?}
    S2 -->|yes| S2b[Ask for a link → check report & period →<br/>register the file → continue]
    S2 -->|no| S3
    S2b --> S3[Step 3 · Read files in memory]
    S3 --> S3b[3b Validate: source of record,<br/>totals vs parts, as-of dates]
    S3b --> S3c[3c Complete: every tab of every workbook]
    S3c --> S3d[3d Analyse: compare · classify ·<br/>root cause · impact · trend]
    S3d --> S4[Step 4 · Write from the template]
    S4 --> S4b[4b Quality gate must exit 0]
    S4b --> S5[Step 5 · Deliver + reviewer checklist]
    S5 --> S6[Step 6 · Publish only if the user says yes]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class S0,S3c c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class S0b,S3d c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class S1,S4 c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class S2,S4b c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class S2b,S5 c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class S3,S6 c5
    classDef c6 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class S3b c6
```

## Guard-rails against hallucination

| Rule | Effect |
|---|---|
| Quote status and blockers in the **files' own words** | No invented progress |
| Impact figures only from formulas whose inputs are **all** in the files | No made-up numbers |
| Links between reports need **two sourced facts** | No invented causality |
| "Not stated in source" instead of a guess | Gaps stay visible |
| Every AI-written sentence is **tagged** (computed / analysed / inferred) | Reviewers see what came from where |
| No personal data; the gate blocks phone numbers and IDs | Privacy by default |

## Quality gate: `scripts/check_report.py`

| Code | Example check |
|---|---|
| F1 | No template placeholders left |
| F3 | Every total equals the sum of its parts (cross-footing) |
| F4 | Every reporting-basis box states "as of" |
| F6 | A "Decisions for leadership" section with the required columns |
| F12 | No empty insight, root cause or impact cells |
| F13 | AI-content counts on the cover match the tags actually used |
| F14 | No phone numbers or ID-like values |
| W1 | A headline figure not found anywhere else in the report |

## Folder contents

| Path | What it is |
|---|---|
| `.claude-plugin/plugin.json` | Plugin manifest for the organisation plugin library |
| `skills/…/SKILL.md` | The skill: tone, message playbook, steps 0–6, rules |
| `references/report-template.html` · `.md` | One template for HTML and Word, with the layout per report family |
| `references/online-mode.md` | How it runs in claude.ai (connectors) vs Claude Code (scripts) |
| `scripts/dv-*.js` | Dataverse: list departments, reports, months, weeks; collect; register a file; user scope |
| `scripts/sp-*.js` | SharePoint: resolve a shared link, read files, upload the result |
| `scripts/check_report.py` | The quality gate |
| `scripts/html_to_docx.py`, `build-docx.ps1` | Word (A4) from the same HTML |

## Results

- **v1.5 → v1.9.1** in 5 releases: online mode, validation gate, full-workbook reading, an analysis layer, then generic rules for any department.
- Reviewers raised **46 feedback points**; **40 (87 %)** were solved in the skill itself.

---

[← Back to all skills](../../README.md) · **Nourhan Aly El-Deweek** · [LinkedIn](https://www.linkedin.com/in/nourhan-aly-el-deweek-09853a221)
