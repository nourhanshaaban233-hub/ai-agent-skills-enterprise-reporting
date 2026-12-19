# 🧠 Executive Report Consolidation & Decision Intelligence

**Ask Claude for "the Strategy report for October" and it builds it for you.** It walks the report tree in Dataverse, reads every child report the teams uploaded to SharePoint, and writes one executive report in Word (A4) and HTML. A 14-rule quality gate must pass before you see it.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Version](https://img.shields.io/badge/version-1.9.1-0A7D70)
![Dataverse](https://img.shields.io/badge/Dataverse-Web%20API-0B556A)
![SharePoint](https://img.shields.io/badge/SharePoint-Graph%20%2F%20REST-038387)
![Python](https://img.shields.io/badge/Python-quality%20gate-3776AB?logo=python&logoColor=white)

---

## Why it exists

Every month, managers wrote executive reports by hand from 5–20 child reports (Excel, Word, PowerPoint, PDF). It took days, numbers were copied with errors, and missing reports were noticed late. This skill makes the process **guided, sourced and checkable**.

## Architecture

```mermaid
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
```

## The conversation, step by step

```mermaid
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
