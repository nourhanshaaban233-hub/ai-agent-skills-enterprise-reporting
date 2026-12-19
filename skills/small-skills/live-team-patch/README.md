# 🔁 Live Team Patch

**"Migrate all Finance data to Live."** This skill mirrors one department's rows across all 21 migration tables from staging to Live. It keeps original IDs, optionally removes Live rows staging no longer has, syncs plan columns and logs everything.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Dataverse](https://img.shields.io/badge/Dataverse-batch%20POST-0B556A)

---

## Flow

```mermaid
%%{init: {'theme':'base','flowchart':{'curve':'basis','htmlLabels':true},'themeVariables':{'fontFamily':'Segoe UI, Inter, Helvetica, Arial, sans-serif','fontSize':'14px','primaryColor':'#D7F2EE','primaryBorderColor':'#0A7D70','primaryTextColor':'#053B35','secondaryColor':'#E4E1FA','secondaryBorderColor':'#5A48C2','secondaryTextColor':'#2A1F72','tertiaryColor':'#FDF1D2','tertiaryBorderColor':'#C98A0B','tertiaryTextColor':'#5C3E00','lineColor':'#7A8BA0','clusterBkg':'#F4F7FB','clusterBorder':'#B8C4D6','edgeLabelBackground':'#FFFFFF','actorBkg':'#D7F2EE','actorBorder':'#0A7D70','actorTextColor':'#053B35','signalColor':'#5A6B80','noteBkgColor':'#FDF1D2','noteBorderColor':'#C98A0B','labelBoxBkgColor':'#E4E1FA','cScale0':'#0A7D70','cScale1':'#5A48C2','cScale2':'#E07A5F','cScale3':'#2C62A0','cScale4':'#C98A0B','cScale5':'#C2477D','cScale6':'#4C8A2B','cScale7':'#0E9AA7','cScaleLabel0':'#ffffff','cScaleLabel1':'#ffffff','cScaleLabel2':'#ffffff','cScaleLabel3':'#ffffff','cScaleLabel4':'#ffffff','cScaleLabel5':'#ffffff','cScaleLabel6':'#ffffff','cScaleLabel7':'#ffffff'}}}%%
flowchart TB
    T[1 · Copy the newest script pair<br/>set TEAMS + DEPTS scope] --> DR[2 · Dry run<br/>create / skip / lookups per table]
    DR --> ASK{3 · Mirror decision<br/>create missing? delete stale?}
    ASK -->|delete approved| BK[Back up → delete]
    ASK --> CP
    BK --> CP[4 · Copy<br/>batched POSTs, continue-on-error,<br/>fill latest-file links, verify counts]
    CP --> PD[5 · plan_diff.py<br/>sync plan columns until no differences]
    PD --> GAP[6 · Gap check across 21 tables]
    GAP --> LOG[7 · Add logs to the change log]
    LOG --> MEM[8 · Note the patch in the handoff file]
    classDef c0 fill:#D7F2EE,stroke:#0A7D70,stroke-width:1.5px,color:#053B35
    class T,LOG c0
    classDef c1 fill:#E4E1FA,stroke:#5A48C2,stroke-width:1.5px,color:#2A1F72
    class DR,MEM c1
    classDef c2 fill:#FCE3DA,stroke:#E07A5F,stroke-width:1.5px,color:#6B2A17
    class ASK c2
    classDef c3 fill:#DCEBFB,stroke:#2C62A0,stroke-width:1.5px,color:#12345C
    class BK c3
    classDef c4 fill:#FDF1D2,stroke:#C98A0B,stroke-width:1.5px,color:#5C3E00
    class CP c4
    classDef c5 fill:#FBE0EC,stroke:#C2477D,stroke-width:1.5px,color:#5E1638
    class PD c5
    classDef c6 fill:#E2F4D8,stroke:#4C8A2B,stroke-width:1.5px,color:#24451A
    class GAP c6
```

## Design points

- **Same script pair per department.** Only the scope lines change, so behaviour is consistent.
- **Copy re-runs the dry run first**, so the numbers you approved are the ones applied.
- **Plan differences** separate "empty in Live" from "really different" (renamed team, new site URL), and the second kind always gets a human look.

---

[← Back to migration skills](../README.md) · **Nourhan Aly El-Deweek**
