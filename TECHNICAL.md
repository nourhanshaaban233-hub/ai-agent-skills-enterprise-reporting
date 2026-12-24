# How the AI skills work inside

This guide shows how the two main skills read data, follow rules and stop mistakes. The AI writes the words. Small scripts check the facts. There is no code here, only diagrams and tables.

[Back to the project](README.md)

---

## 1. Architecture

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    U["<b>Person</b><br/>asks in the chat"]
    S["<b>Skill</b><br/>Steps and rules<br/>in plain text"]
    T["<b>Scripts</b><br/>Read and write<br/>data"]
    D["<b>Sources</b><br/>Dataverse, SharePoint<br/>Azure DevOps"]
    K["<b>Checks</b><br/>Fixed rules<br/>not AI"]
    O["<b>Result</b><br/>Report or<br/>saved task"]
    U --> S --> T
    D --> T
    T --> K --> O
    classDef k0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class U,D k0
    classDef k2 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class S,T k2
    classDef k3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class K k3
    classDef k4 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class O k4
```

## 2. Skill 1: the executive report

| Step | Input | What happens | Rule | Output |
|---|---|---|---|---|
| **1. Choose** | Department, report, month | Lists what exists | Only existing reports can be chosen | One parent report |
| **2. Collect** | Parent report | Walks down the tree and takes the newest file of each child report | Weekly reports: the right week of the month | List of files, and what is missing |
| **3. Fill a gap** | Link from the user | Checks the link and saves it as a file of this report | This is the only write before the approval | Complete list |
| **4. Read** | Word, Excel, PowerPoint, PDF | Reads all files in memory | Every tab must be read | Facts with their source |
| **5. Write** | Facts | Fills the template and draws charts from the same numbers | Nothing is guessed. *Not stated in source* is a valid answer | Draft in HTML |
| **6. Check** | Draft | 14 rules | One failure stops the report | Pass, or a list of mistakes |
| **7. Publish** | Approved draft | Makes the Word file, uploads and registers it | Only after a yes from the person | Report in the right folder |

## 3. The quality gate

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart LR
    S0["<b>Draft</b><br/>HTML"]
    S1["<b>Read the parts</b><br/>Tables, boxes<br/>and tags"]
    S2["<b>14 rules</b><br/>must pass"]
    S3["<b>4 warnings</b><br/>a person looks"]
    S4["<b>Output</b><br/>Pass, or the place<br/>of each mistake"]
    S0 --> S1 --> S2 --> S3 --> S4
    classDef k0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class S0 k0
    classDef k2 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class S1 k2
    classDef k3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class S2,S3 k3
    classDef k4 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class S4 k4
```

| Group | What the rules look for |
|---|---|
| Complete | No empty placeholders, right section numbers, all tabs read, at-a-glance table, About line |
| Right numbers | Every total equals the sum of its parts (0.5% tolerance), differences between sources are explained, every table says *as of* |
| Useful | Every insight has a cause and an effect on money. Every decision has a priority and a level |
| Honest | The number of AI-written sentences on the cover equals the tags in the text |
| Safe | No phone numbers, long IDs or other personal data |

## 4. Skill 2: the task skill

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart TB
    A["<b>Request in the chat</b><br/>or an Excel file"]
    B["<b>May this person</b><br/>change this task?"]
    C["<b>Are title, parent, dates,</b><br/>hours and proof right?"]
    N["<b>Stop</b><br/>and explain the rule"]
    P["<b>Preview</b><br/>checked by the server"]
    Y["<b>Does the person say yes?</b><br/>"]
    O["<b>Save</b><br/>and keep the old value for undo"]
    A --> B
    B -->|No| N
    B -->|Yes| C
    C -->|No| N
    C -->|Yes| P --> Y
    Y -->|No| N
    Y -->|Yes| O
    classDef k0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class A k0
    classDef k1 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class N k1
    classDef k2 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class P k2
    classDef k3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class B,C,Y k3
    classDef k4 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class O k4
```

## 5. Scripts: input and output

| Script | Input | Output |
|---|---|---|
| `dv-list-departments.js` and the other list scripts | Department or report | What can be chosen |
| `dv-collect.js` | Parent report and period | All child files, on time, late or missing |
| `dv-register-file.js` | Link and report | One new row in Dataverse |
| `sp-read-files.js` | List of files | Text and tables |
| `check_report.py` | Report in HTML | Pass, or a list of mistakes |
| `html_to_docx.py` | Report in HTML | Word file, A4 |
| `ado.ps1` | Change to a task | Preview, saved change, undo |
| `bulk_template.py` | List of tasks | Excel file to fill in |

## 6. Libraries and functions

| Library | Functions | Used here for |
|---|---|---|
| Python | `HTMLParser` `re` | Read the report and find patterns |
| python-docx | `Document` | Make the Word file |
| openpyxl | `Workbook` | Make the Excel template |
| PowerShell | `Assert-MayChange` `Test-Evidence` `Test-ParentOwner` `Write-Change` | Rules before a task is saved, and the log for undo |
| Browser | `fetch` | Dataverse and SharePoint with the rights of the signed-in person |

## 7. Limits

- The checks find wrong totals and missing parts. They cannot know if a sentence is a good reading of the facts. A person must read the report.
- The scripts see only what the signed-in person may see.
- Table and column names are examples. Each company must use its own.

---

[Back to the project](README.md)
