# 🔁 Live Team Patch

**"Migrate all Finance data to Live."** This skill mirrors one department's rows across all 21 migration tables from staging to Live. It keeps original IDs, optionally removes Live rows staging no longer has, syncs plan columns and logs everything.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Dataverse](https://img.shields.io/badge/Dataverse-batch%20POST-0B556A)

---

## Flow

```mermaid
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
```

## Design points

- **Same script pair per department.** Only the scope lines change, so behaviour is consistent.
- **Copy re-runs the dry run first**, so the numbers you approved are the ones applied.
- **Plan differences** separate "empty in Live" from "really different" (renamed team, new site URL), and the second kind always gets a human look.

---

[← Back to migration skills](../README.md) · **Nourhan Aly El-Deweek**
