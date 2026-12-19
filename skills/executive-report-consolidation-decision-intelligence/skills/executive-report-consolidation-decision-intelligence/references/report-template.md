# Executive report template (learned from the manual Contoso executive reports)

The template follows the reports the teams write by hand, for example:
- Group Strategy Report (Oct W4)
- Strategy Report <Mon> W<n>
- SMO Medical / Paramedical executive conclusion
- BT Consolidated Transformation Portfolio
- AHJ Finance Executive Report
- Business Unit A Report Group
- Pharmacy conclusion EGY

Use the skeleton in `report-template.html` (same folder). It has the CSS and every block below.

**Never invent content.** Every number, owner and date must come from a child file. If a field isn't in the source, write "Not stated in source".

## AI transparency tags (every section, every report)
Content taken from the child reports carries **no tag**: it simply stands on the report it came from (the Reporting basis box and Appendix A/B show the source). **Everything the AI adds is tagged where it appears**, in the text, tables, charts and tiles:

| Tag (exact text) | Use for | Examples |
|---|---|---|
| **AI-computed** | Any number the AI calculated rather than read: sums across regions or children, Ach %, deficit, growth, shares, averages, coverage %, counts, gap ranking | "Group total <amount> `AI-computed`"; a K2 bar built from computed Ach % |
| **AI analysis** | Any judgment or interpretation: the executive conclusion's reading, key-message claims, "Insight" lines, root-cause / diagnostic labels the file doesn't state itself, common themes, priorities, risks, implications | "**Delivery is running at two-fifths of commitment.** `AI analysis`" |
| **AI-recommended** | Any action, decision, unblock, owner suggestion or next step that the files don't explicitly ask for | A decision row proposed from a delayed project |

Rules:
- Tag at the smallest unit that's AI: the cell, the sentence or the bullet, not the whole section. A sentence that only restates sourced facts gets no tag; add one as soon as it ranks, judges, links causes or recommends.
- In HTML use `<span class="ai-c">AI-computed</span>`, `<span class="ai-a">AI analysis</span>`, `<span class="ai-r">AI-recommended</span>` (styles in `report-template.html`; single class names so Word keeps the colours). Chart titles get the tag when any plotted value is AI-computed.
- Never mention "reported", "source", "AI" or "Claude" next to untagged content. Untagged = taken from the report.
- Don't remove proposed or recommended content: tag it. Only **strict mode** removes it (below).

## Strict mode (only when the user asks: "strict", "facts only", "no recommendations", "بدون توصيات")
- **Decisions:** only those a child file states explicitly (an escalation, a decision requested, an approval needed). No AI-recommended rows.
- **Diagnostics:** only when the file names the cause in its own words. No AI mapping to the diagnostic vocabulary.
- **Summary and key messages:** facts and AI-computed figures only, no AI analysis sentences.
- **Analysis:** comparisons, the favourable / non-favourable table (by figures only), trend and country tables stay. "How the numbers connect" and inferred root causes are removed; the insight table keeps file-stated causes and "Needs investigation".
- AI-computed figures are still allowed and tagged.
- The cover shows "Mode: Strict (facts only)".

## Difference flags (computed vs reported)
When the AI computes a figure that a child file also reports (Ach %, totals, deficit, growth…) and they differ by more than rounding (> 0.5 percentage points, or > 0.5% of the value):
- Show **both** wherever the figure appears: "<value> (in report) · <computed value> `AI-computed`". Never pick one silently. Charts use the figure from the report and note the difference under the chart.
- List it in section 8: `Child | Measure | In report | AI-computed | Difference | Likely reason (rounding / different base / period / formula) | Reconcile with`.
- Add it to the reviewer checklist.

## Validated figures only (SKILL.md Step 3b)
- One value per measure across the whole report. The value comes from the **source of record** (month-close over weekly, later cut-off over earlier, actual and target from the same file, Finance for financial figures).
- Any table with a total uses `<table class="sum">`, `<tr class="total">` for the total and `<tr class="recon">` for a reconciliation line. Parts + reconciliation = total.
- A second baseline, target or funnel from another source is shown **only** as a `recon` line or in section 8, never as an equal headline.
- Every source shows its **as of** date (basis box). When the sources of one table stop at different dates, add a `.src` line under it: "File A to W3 · File B to day 26 · File C W4".
- Total rows name exactly what they add up ("Total Region A", "Total Region A + Region B"); never a label that hides another unit.
- **Not applicable is allowed.** When the files don't support a required analytic block (1.3, 4.1), write `<p class="na"><b>Not applicable:</b> <reason></p>` instead of filling it.
- **No personal data**: names of patients, clients or employees, phone numbers, IDs or case rows never appear — aggregates only. Owners named in a plan are fine.
- `scripts/check_report.py` enforces these rules.

## Section numbering
Sections are numbered 1, 2, 3… **after** the optional ones are removed. Without Committees, Decisions becomes 5, Coverage 6 and Data issues 7. Any "see section N" in the text uses the final number.

## 0. Cover block (always)
| Field | Value |
|---|---|
| Title | "<Parent name> — Executive Report" (e.g. "Group Strategy — Executive Report") |
| Subtitle | What it consolidates, e.g. "Strategies, Projects, TOT, Technology & Enterprise Conclusion" or "KSA & Egypt Digital Performance" |
| Reporting period | "October 2026" or "October 2026 – Week 4"; add "(in progress, data to <date>)" for the current month, and "(data to <earliest as-of>)" when the sources stop before the period ends |
| Scope | Units actually covered (regions, countries, BUs — only those with data) |
| Prepared by | "Generated from Dataverse submissions for <department>" |
| Issue date | Today |
| Version · Data cut-off | "v1.0 · Data cut-off <latest submittedOn among files used>" |
| Coverage | "<X> of <N> child reports submitted (<pct>%)" |
| AI content | "<a> AI-computed figures · <b> AI analysis statements · <c> AI-recommended decisions · <d> differences flagged — review in Appendix C" · "Mode: Standard" or "Mode: Strict (facts only)" |

## 1. Executive summary (always first, at most 1 page)
1. **1.1 Executive conclusion.** One paragraph of 4–6 sentences:
   - the headline position with the key figures (achievement vs target, the biggest gap);
   - the main cause;
   - what leadership must decide.
2. **1.2 Key messages.** 5–7 numbered items, each a **bold one-line claim** followed by 1–2 sentences of figures, for example "**<bold claim>.** `AI analysis` <figure from the file> against <figure from the file>." (the figures are from the file, so untagged; the claim is the AI's reading, so tagged). Order them: performance vs target → where value is lost → root cause → risks → wins → data quality.
3. **1.3 Performance at a glance** (`<table class="fnf">`): three columns
   `Favourable | Non-favourable | Needs attention`, each with short items "<unit> — <% of target>; <vs last year>". Then one line: "Best: <entity> (<driver>) · Weakest: <entity> (<driver>)". Only measures with a target or comparison are classified: favourable ≥ target or clearly up vs last year; non-favourable < 90% of target or down vs last year; needs attention = on target but with a risk signal **stated in the files**. Tag the block `AI analysis`; computed growth `AI-computed`. When no measure has a target or comparison: `<p class="na"><b>Not applicable:</b> the submitted files report status, not targets.</p>`
4. **1.4 Snapshot table.** One row per sub-report or sector (or per region when the parent is single-function). Columns are whichever of these the files support:
   `Sector / sub-report | Headline KPI ACH | Revenue / volume ACH | vs last year | vs last month | YTD ACH | Delayed projects | Coverage (submitted/total) | Headline (one phrase)`.

## 2. Coverage at a glance
- Per sub-report and total: `Children | On time | Late | Missing | Coverage % | Not readable`.
- A sub-report with 0 submissions gets a single note line.

## 3. Performance (one part per sub-report; inside it, one section per child)
Each child section follows this order:
0. **About this report** (`<p class="about">`), one line before any figure: what the report is for, its period, its scope and the units it covers, e.g. "*About this report:* <unit> performance — <measures>; <period>; <units covered>."
1. **Reporting basis box**: a 2-column table:
   `Source report(s)` | file name(s) as links · period · **as of <date / week>** · submission status (On time / Late) · uploaded date. One line per file used.
2. **Unit split.** Use the units the file reports by. When it uses regions: `Egypt`, then `Saudi Arabia (KSA)`, then `Group / cross-region`, then any other region, as the file has them. If the file isn't split, use one subsection.
3. Inside each unit, use **only** the blocks the file supports (delete the rest, no empty headings):
   - **Achievement table**, standard columns:
     `Measure | Baseline | Actual | Target | Deficit vs target | Ach % | Growth vs baseline`
     (add `Historical` / `Growth vs historical` when they're given). Units go in the header, e.g. "(EGP)" or "(SAR)".
   - **Financial results table** (only when a P&L or financial tab exists): the file's own lines (e.g. revenue, EBITDA, margin, net profit, cost ratio vs target) for the period, plus a YTD row when given.
   - **Drivers** (2–5 bullets, only drivers the file states, with its figures). An interpretation the file doesn't state is `AI analysis`.
   - **Strategy / project table**: `Strategy / Project | Status (file) | Key update / gap | Root cause | Next action | Owner | Due date`. Off-track and decision lines only; group rows by the file's units with `<tr class="group">`. The other lines are counted in one `.src` line and listed in Appendix B.
   - **Zero-line table** (any line at or near 0% of target): `Line | Target | Status and blocker (file) | Corrective action | Owner | Due`. Status and blocker exactly as the file writes them; no stage ladder; "Status not stated in source" when absent.
   - **Raw data summary** (when a child sent raw data): rows, totals and the split by the file's grouping column (`AI-computed`), aggregates only.
   - **Diagnostics**: 2–5 bullets naming the root cause in the Contoso diagnostic vocabulary: Activities Delays / Cancellation · Resources (Time) · Resources (Budget) · Team Performance · Cashflow · Dependency · Adoption. A cause the file states is untagged; a cause the AI inferred or mapped gets `AI analysis` (strict mode: file-stated causes only).
   - **Legend** (`<div class="dlegend">`) at the first use of impact percentages or diagnostic labels: "Conversion = share of the gap from leads not converting · Throughput = share from capacity / volume · SLA = share from turnaround and service delays" (use the file's own definitions when it gives them).
4. Keep each child to roughly half a page. Pick the figures an executive needs; don't copy whole sheets.

## 4. Where the value is lost and why
- **4.1 Insight table** (`<table class="insight5">`, when there is any significant gap; at most about 8 rows):
  `Observation | Variance | Root cause | Financial impact | Implication`, grouped by cause with group rows using the files' cause wording or the diagnostic vocabulary. When there are no gaps against target: `<p class="na"><b>Not applicable:</b> …</p>` (qualitative reports use the delayed-projects table instead).
  - Observation and Variance come from the files (variance `AI-computed` when calculated).
  - Root cause: the file's own words (untagged), an inferred cause with its evidence (`AI analysis`), or **"Needs investigation"**. Never an empty cell, never a guess.
  - Financial impact: a currency figure only from a formula whose every input is in the files (`AI-computed`, formula in Appendix C), or "not quantifiable from the files". Never estimate an input.
  - Implication: why it matters to management (`AI analysis`).
- **4.2 How the numbers connect** (bullets, `AI analysis`; omit in strict mode and when there are none): only links backed by two sourced facts, naming both sources.
- **4.3 Trend** (only with at least three period points): the period table; a run-rate "if the pace continues" figure may appear here only (`AI-computed`), never in tiles, key messages or the conclusion; next period only as booked or planned in the files.
- **Unit table** (in section 3, when the files report by country / branch / BU / specialty): the unit and the measures the file gives.
- **Top gaps table:** `# | Department / child | Region | Gap (value) | % of total gap | Cumulative %`. Include it only when at least 3 children give a target and actual in the same unit.
- **Delayed projects table:** `Child | Delayed project | Diagnostic gap / root cause | Owner | Decision needed`.

## 5. Committees (only if the files report them)
- TOT / Digitalization committee: `Function | Held (Y/N) | Score | Open actions | Escalation`.

## 6. Decisions for leadership (always, even if short)
- Table: `# | Decision or unblock needed | Owner to act | What it releases | Child / sector | Due | Priority | Level | Origin`.
- **Priority**: High (blocks revenue or a critical gap now), Medium, Low; from the file when stated, otherwise `AI analysis`.
- **Level**: *Operational* (the department can act) or *Top management* (needs leadership approval or a cross-department decision). List Top management rows first within each origin.
- Include every **pending approval, go/no-go, hold or sign-off** found in the plan or notes (Step 3c) as a "Requested by" row.
- **Origin** is either "Requested by <child report>" (the file explicitly asks for it: an escalation, approval or decision needed) or `AI-recommended` (proposed by the AI from delays, gaps or risks in the files). List the requested ones first.
- For an AI-recommended row: owner and due date only if a file names them, else "To be assigned"; "What it releases" is also `AI analysis` unless the file states it.
- An "Insight" sentence before the table that says what the decisions have in common, tagged `AI analysis`.
- Strict mode: only "Requested by" rows. If there are none, write "No decisions were requested in the submitted reports."

## 7. Coverage table (always)
- Every child in tree order: `# | Sub-report | Child report | Status | Files | Latest file used | Upload folder | Note`.
- **Upload folder (from the report reference)** comes **only** from the child's `rpt_reportreference`: `rpt_siteurl` + `rpt_documentlibrary` + `rpt_folderpath` (a library of "Documents" is the "Shared Documents" URL). Never use the folder where a file was found, the sheet links or an old-data folder instead.
  - Show the text `Site › Library › folder path` (e.g. **Transformation** › Shared Documents › Pricing and Coding/SMO) as a link, for every row including missing and late children.
  - Check each distinct folder once (read-only, `GetFolderByServerRelativePath(...)/Exists`). If it doesn't exist, add "Folder not found in SharePoint" under the link. If the path contains `old data`, add "Archive (old data) — not an upload folder". Still show the reference value; never replace it.
  - List the flagged references in section 8 so they can be corrected. The skill does not edit references.

## 8. Data issues and reporting integrity (always)
- List figures that conflict between files, missing columns or months, stale periods (e.g. August figures in an October file), unreachable or encrypted files, and draft files marked Submitted.
- Name the reconciliation each one needs before a decision is made on it.
- **Differences between AI-computed and reported figures** (see "Difference flags"): one table, always present when any exist.
- **Reconciliation** (whenever a `recon` row or a second baseline exists): `Child | Measure | Parts / value A (source, as of) | Total / value B (source, as of) | Gap | Likely cause | Owner to reconcile`.
- **Source-of-record choices** (whenever two files gave the same measure): `Child | Measure | Used (file, as of) | Not used (file, as of) | Rule`.
- **Stale sources**: tabs or dashboards dated before the report period, with "send the <period> version".
- **To agree**: baselines or targets that two teams report differently ("Agree one official baseline for <measure> — <team A> and <team B>").

## Appendix A: Sources
- Table: `Child report | File | Period | Uploaded | Used for`.

## Appendix B: Source notes per child (always)
- The facts extracted from each child's files (the working notes of Step 3), one short block per child in tree order: files, period, status, then the facts as bullets (untagged = from the file; `AI-computed` where calculated).
- **Tabs read** table per child: `File | Tab | Read / Skipped | What it gave / why skipped`, where the status is Read, Read (searched), Read (summarised) or Skipped. Every tab of every file used is listed (reference lists and superseded weekly copies may be grouped in one row), so a reviewer can see what was covered and how.
- **Still not stated:** the actions or decisions whose owner or due date no file gives (after the Step 3c lookup).
- This is how the report carries its own evidence. The run's only deliverables are the .html and the .docx; working notes are not delivered separately.

## Appendix C: Reviewer checklist — AI content to approve (always, last page)
- One line before the table: "Approve or correct each item before this report is published or circulated."
- Table: `# | Section | Item (short quote) | Type | Basis (files / formula / reasoning) | Approved ☐ | Comment`.
  - Type = AI-computed · AI analysis · AI-recommended · Difference.
  - **Every** AI-recommended decision and **every** difference flag is listed individually.
  - AI-computed figures: list each one used in sections 1, 4 and 6 and in the KPI tiles, with its formula ("Σ Actual Egypt + KSA", "Actual ÷ Target"). In section 3 group the routine ones per child ("Ach % for 6 measures, Actual ÷ Target").
  - AI analysis: list the executive conclusion, each key message and each Insight line, the favourable / non-favourable classification, each "How the numbers connect" link and each inferred root cause with its evidence.
  - Every financial-impact figure and run-rate landing is listed with its formula ("volume shortfall × the file's average price", with the numbers and their source tabs).
- End with a sign-off line: `Reviewed by ________  Date ________`.
- Totals at the top must equal the counts on the cover.

## Charts and diagrams
Every report gets **3 to 6 visuals**, chosen from the kit below, wherever the data supports them. The markup is in `report-template.html`.
| Code | Visual | Where | Use when |
|---|---|---|---|
| K1 | KPI tiles (3–4 big numbers) | Under 1.3 Snapshot | Always: headline achievement, gap, coverage X/N, decisions count |
| K2 | Achievement bars, colour by RAG (green ≥ 90%, amber 70–89%, red < 70%) | 1.3 and each sub-report in section 3 | 2+ entities/BUs with actual and target in the same unit |
| K3 | Coverage strip (on time / late / missing) | Section 2 | Always |
| K4 | Stacked mix bar (e.g. conversion / throughput / SLA, or project status mix) | Section 3 or 4 | The files give a percentage split |
| K5 | Gap share bars (each gap as % of the total gap) | Section 4 | 3+ gaps in the same unit |
| D1 | Report tree diagram (parent → sub-reports → children, coloured by status) | Section 2 or 7 | Always when there are 2+ sub-reports |
| D2 | Funnel diagram (leads → reached → booked → visits/cases) | Section 3 | The files give funnel stages |
Rules:
- **K-visuals are HTML tables** (`table.bar` / `table.track` with cell widths in %). They render the same in the browser and in Word. Give every bar table `title="bar"`.
- **D-visuals are inline `<svg>`** with explicit `width` and `height`. `build-docx.ps1` turns each one into an embedded PNG for Word (through headless Edge); the HTML keeps the SVG.
- Each visual has a title (`.ct`) that states the measure, unit and period, plus the `AI-computed` tag when any plotted value was calculated by the AI (no tag when every value comes straight from the files).
- Numbers on a chart must equal the numbers in the tables next to it. Never draw a chart from estimates or from data the files don't give.
- Cap bar widths at 100%. Show the real percentage in the value column (e.g. 138%).
- Keep labels short; a chart must read on its own in a printed page.

## Variants by kind of parent
| Parent kind | Emphasis |
|---|---|
| **Group / strategy** (top-level, many sub-reports) | Sections 1 and 4 are central. Sections 3 are short (1–3 bullets per child plus the basis box). Add "Technology" and "Process / BT" parts when those sub-reports exist. |
| **Functional executive** (SMO Medical, Paramedical, Non-Medical, BD) | Region first (EGY then KSA). Per region: financial achievement → POC / strategy table → critical focus areas. Then the TOT section. |
| **Finance executive** | Revenue & volume achievement table first (Baseline / Actual / Target / Deficit / Ach % / Growth), then specialty and function achievement, then diagnostics per function. |
| **Digital / marketing** | KPI tiles (volume, revenue, CPP, conversion vs target) → what happened → top 5 priorities → per-unit achievement table → channel and specialty diagnosis. |
| **Pharmacy / channel-based** | Per channel: Historical / Baseline / Target / Actual for volume and revenue, then growth and Ach %. Then by BU. |
| **Business Unit A** | Per unit (Unit 1, Unit 2, Unit 3, …): financial overview (target, achievement, historical, Ach %), then strategy status, root cause, corrective action, escalation. |
| **Process / BT** | Put an "Insight" line before every table: portfolio at a glance → where the 80% comes from → cross-cluster dependencies → decisions. |

## Writing style
- Plain executive English, short sentences, numbers with thousands separators and units.
- Percentages: one decimal place, or none if it's a whole number.
- Bold claim first, evidence after. No adjectives without a figure.
- Write "No submission for <period>" for missing children. Never fill them from other sources.
