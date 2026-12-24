# 🤖 AI Skills for Company Reports and Tasks

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/overview-dark.svg">
  <img src="assets/overview-light.svg" width="480" alt="Executive reports built from live company data. A draft goes through 14 checks before it becomes an executive report. 87% of reviewer feedback solved. 7 AI skills in this project.">
</picture>
</p>

Seven skills I built for Claude, an AI assistant. The main one writes a department's executive report from live company data. Another updates tasks by chat.

- **Problem:** Managers wrote long reports by hand every month. AI can help, but it can also invent facts.
- **What I did:** Taught the assistant the team's rules, connected it to the real data, and wrote a check that stops any report breaking one of 14 rules.
- **Result:** Reviewers raised 46 points and 40 of them (87%) were solved in the skill.

**[See the report skill](skills/executive-report-consolidation-decision-intelligence)** · **[See the task skill](skills/azure-devops-ea-tasks)** · [All seven skills](#skills-in-this-repo)

*Claude skills, Dataverse, SharePoint, Azure DevOps, Python, PowerShell*

> **Work project.** The logic and structure are real. Company names, addresses, people and data were removed. Addresses such as `yourorg.crm.dynamics.com` are placeholders.

---

## Skills in this repo

| Skill | What it does | Highlights |
|---|---|---|
| [**Executive Report Consolidation & Decision Intelligence**](skills/executive-report-consolidation-decision-intelligence) | Builds a department's executive (parent) report from the child reports teams submit: **live Dataverse → SharePoint files → one report in HTML + Word (A4)** | Guided conversation · report-tree walk · gap filling · charts from source numbers · 14-rule quality gate · AI-content tags · reviewer checklist · v1.9.1 in the org plugin library |
| [**Azure DevOps EA Tasks**](skills/azure-devops-ea-tasks) | Lets every member of the Enterprise Architecture team manage Epics → Features → Backlog items → Tasks in Azure DevOps Server by chatting, one item or in bulk from Excel | Team rules enforced by script · server-checked preview before saving · undo · 4 h/day compliance policy · data-quality and sprint reports · weekly updates posted to Dataverse |
| [`dataverse-migration-rules`](skills/small-skills/dataverse-migration-rules) | Standing rules, environments, backups and change log for any read/write on the SharePoint & Teams Dataverse tables | Loaded first, so every other skill follows the same guard-rails |
| [`live-team-patch`](skills/small-skills/live-team-patch) | Mirrors one department's data (21 tables) from the build environment to Live | Dry run · keeps original IDs · optional delete of stale rows · log |
| [`report-structure-upload`](skills/small-skills/report-structure-upload) | Turns a department's new report-structure Excel into report-reference rows | Review sheet first, with the mapping explained |
| [`reports-data-quality`](skills/small-skills/reports-data-quality) | Re-runs the data-quality checks that block the reporting cycle and refreshes the dashboard | Blank or missing data found before month end |
| [`site-hero-images`](skills/small-skills/site-hero-images) | Sets the banner image per department SharePoint homepage through Dataverse | Content managed as data, not page edits |

📖 **Every skill has its own README** with diagrams and design notes:
[Executive Report Consolidation](skills/executive-report-consolidation-decision-intelligence/README.md) · [Azure DevOps EA Tasks](skills/azure-devops-ea-tasks/README.md) · [Migration skills overview](skills/small-skills/README.md) → [rules](skills/small-skills/dataverse-migration-rules/README.md) · [team patch](skills/small-skills/live-team-patch/README.md) · [structure upload](skills/small-skills/report-structure-upload/README.md) · [data quality](skills/small-skills/reports-data-quality/README.md) · [hero images](skills/small-skills/site-hero-images/README.md)

## 1 · Executive Report Consolidation & Decision Intelligence

### Architecture: four layers, one direction of flow

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    subgraph SP["📁 SharePoint · where files live"]
        A1[Smart Content Hub uploader<br/>pick report + period, upload]
        A2[Report folder per reference<br/>site + library + folder path]
        A3[Department sites]
    end

    subgraph DV["🗄️ Dataverse · source of truth"]
        B1[Report reference<br/>key · department · frequency ·<br/>folder path · due-date rule]
        B2[Report tree<br/>parent ← child links, multi-level]
        B3[Submission<br/>year · month · week ·<br/>on time / late · latest file]
        B4[Submission file<br/>name · link · drive id · item id]
        B1 --> B2
        B1 -->|1 → many| B3
        B3 -->|1 → n| B4
    end

    subgraph SK["🤖 Claude skill · reads, then writes"]
        C1[Choose<br/>department → report → month → week]
        C2[Collect<br/>walk the tree · each child's<br/>submission and files]
        C3[Fill a gap<br/>user pastes a link →<br/>checked → registered]
        C4[Read & write<br/>files in memory · facts only ·<br/>charts from the same numbers]
        C1 --> C2 --> C3 --> C4
    end

    subgraph OUT["📄 Output · per parent, per period"]
        D1[Executive report<br/>Word A4 + HTML]
        D2[Coverage table<br/>on time · late · missing]
        D3[Appendix · source notes]
        D4[Publish with approval<br/>recorded as the parent's submission]
    end

    SP --> DV --> SK --> OUT
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class A1,A2,A3 c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class B1,B2,B3,B4 c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class C1,C2,C3,C4 c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class D1,D2,D3,D4 c3
    style SP fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
    style DV fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
    style SK fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
    style OUT fill:#F4F7FB,stroke:#B8C4D6,stroke-width:1px,color:#33415C
```

### End-to-end flow

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
sequenceDiagram
    autonumber
    participant T as Team
    participant H as Smart Content Hub
    participant D as Dataverse
    participant U as User
    participant C as Claude skill
    participant S as SharePoint
    T->>H: Upload child report into its reference folder
    H->>D: Register submission + file (on time / late vs due date)
    U->>C: "Generate the Strategy report for October"
    C->>D: Walk the report tree, list each child's latest submission
    C-->>U: Missing child? Ask for a link
    U->>C: Pastes link
    C->>D: Check report + period, register the file
    C->>S: Read every file (docx, xlsx, pptx, pdf, csv) in memory
    C->>C: Write report, build charts, run quality gate (14 checks)
    C-->>U: Report + reviewer checklist
    U->>C: Approve
    C->>S: Upload to the parent's folder
    C->>D: Record as the parent's submission
```

### Guard-rails against hallucination

- Status and blockers are quoted in the **files' own words**.
- Impact figures only from formulas whose inputs are **all in the files**.
- Links between reports only with **two sourced facts**.
- "Needs investigation", "not quantifiable" or "Not stated in source" instead of a guess.
- No personal data (names, phones, IDs). The quality gate blocks the report if any appears.
- Every AI-written sentence is tagged so reviewers can see what was inferred.

### Quality gate: `scripts/check_report.py`

A deterministic Python check that must exit 0 before a report is delivered. It has **14 FAIL rules** and **4 WARN rules**, for example:
- **F3:** every total row must equal the sum of the rows above it (cross-footing).
- **F4:** every reporting-basis box must state "as of".
- **F12:** no insight without a root cause and a financial impact.
- **F13:** the AI-content counts on the cover must match the tags actually used.
- **F14:** no personal data, such as phone numbers or long IDs.
- **W1:** any headline figure that appears nowhere else in the report is flagged.

```bash
python scripts/check_report.py "Strategy report - Oct 2026.html"
python scripts/html_to_docx.py "Strategy report - Oct 2026.html"   # Word (A4) from the same template
```

### Release history (excerpt)

| Version | Change |
|---|---|
| 1.5 | Online mode in claude.ai, AI tags, strict mode, reviewer checklist, one template for HTML + Word |
| 1.6 | Validation gate: source of record, totals vs parts, as-of dates, reconciliation |
| 1.7 | Reads every tab of every workbook; owners and dates from plans; approvals → decisions |
| 1.8 | Analysis layer: compare, classify, connect, root cause, impact, trend, insight table |
| 1.9 | Generic rules for any department; privacy rule and masking; checker blocks personal data |

Reviewers raised **46 feedback points**. **40 were solved in the skill (87%)**.

## 2 · Azure DevOps EA Tasks

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    U[Team member<br/>'log 3h on my task',<br/>'upload my tasks'] --> SK[Claude skill]
    X[Excel bulk template] --> SK
    SK --> R{Team rules<br/>enforced by ado.ps1}
    R -->|blocked| E[Explain the rule<br/>and how to fix]
    R -->|ok| P[Server-checked preview]
    P -->|user confirms| ADO[(Azure DevOps Server<br/>REST API)]
    ADO --> UNDO[Undo log]
    ADO --> REP[Reports: per person · group ·<br/>sprint · 4 h/day compliance ·<br/>data quality]
    ADO --> WK[Weekly update script] --> DV[(Dataverse<br/>project hub)]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class U,UNDO c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class SK,REP c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class X,WK c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class R,DV c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class E c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class P c5
    classDef c6 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class ADO c6
```

- **Work-item hierarchy:** Epic (project) → Feature (phase) → Backlog item (milestone) → Task.
- **Actions:** add, update, log hours, close, move sprint, reassign, delete. One at a time or in bulk from Excel.
- **Rules are code, not prompts.** `ado.ps1` checks titles, parents, owners, dates and hours before anything is saved, and the skill explains *why* when a rule blocks a change.
- **Compliance:** checks every member against the *Repetitive Non-Compliance Policy* (4 hours logged per working day).
- **Setup:** copy `references/team.example.json` to `team.json` and fill in your team.

## Repository structure

```
skills/
├── executive-report-consolidation-decision-intelligence/
│   ├── .claude-plugin/plugin.json
│   └── skills/…/
│       ├── SKILL.md                 # the skill: conversation, steps, rules
│       ├── references/              # report template (HTML + MD), online mode
│       └── scripts/                 # dv-*.js (Dataverse), sp-*.js (SharePoint),
│                                    # check_report.py, html_to_docx.py, build-docx.ps1
├── azure-devops-ea-tasks/
│   ├── SKILL.md
│   ├── references/                  # process, sprints, example roster & project map
│   └── scripts/                     # ado.ps1, bulk_template.py, weekly updates
└── small-skills/                    # 5 focused skills for the Dataverse migration
```

## Install

Copy a skill folder into your Claude skills directory, or zip the plugin folder and add it as an organisation plugin in claude.ai. Then replace the placeholders (`yourorg`, `contoso`, `your-ado-server`) with your own environment.

---

**Nourhan Aly El-Deweek** · [LinkedIn](https://www.linkedin.com/in/nourhan-aly-el-deweek-09853a221) · [More projects](https://github.com/nourhanshaaban233-hub)
