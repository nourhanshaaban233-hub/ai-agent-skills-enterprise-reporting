# 🛡️ Dataverse Migration Rules

**The guard-rail skill.** Every other migration skill loads it first. It gives Claude the user's standing rules, the environments, the sign-in pattern, the key tables and where the change log lives, so no skill can act outside them.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Dataverse](https://img.shields.io/badge/Dataverse-Web%20API-0B556A)

---

## What it contains

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
mindmap
  root((Migration rules))
    Environments
      Staging - change here first
      Live - production
    Sign-in
      One token per script
      Stop unless WhoAmI matches
    13 standing rules
      Ask before every write
      Never create folders
      Back up before delete
      Keep original IDs
      Only 21 migration tables
      Log everything in Excel
    Key tables
      Channel plans
      Folders
      Report reference
      Submissions and files
      Site information
    Playbook
      Copies and patches
      Deletes and rollbacks
      Report uploads
      Images and dashboards
```

## The rules that matter most

| Rule | Why |
|---|---|
| **Ask before every write.** Dry run first; a "yes" covers only what it was given for | Nothing changes in Live by surprise |
| **Back up before any delete.** Deletes are guarded to the IDs in the backup | Every delete can be undone |
| **Rows keep their original IDs** from staging to Live | Lookups and links stay valid |
| **Hard guard on entity sets:** only the 21 migration tables are written | A bug can't touch other business data |
| **Restrict cascades** on submissions and files; clear in a fixed order | No orphaned or blocked rows |
| **Log everything** in one Excel change log | Full audit trail |

---

[← Back to migration skills](../README.md) · **Nourhan Aly El-Deweek**
