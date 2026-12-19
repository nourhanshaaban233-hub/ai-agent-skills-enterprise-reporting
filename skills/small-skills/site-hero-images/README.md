# 🖼️ Site Hero Images

**Give every department homepage its own banner, managed as data instead of page edits.** The image is stored on the site's row in Dataverse, and the department page API serves it behind the uploader bar.

![Claude](https://img.shields.io/badge/Claude-Agent%20Skill-D97757)
![Dataverse](https://img.shields.io/badge/Dataverse-image%20column-0B556A)

---

## How the page finds its image

```mermaid
flowchart LR
    PAGE[Department homepage] -->|/api/sites/slug/image| API[Department Page API]
    API --> INFO[(Site information row<br/>image column)]
    INFO -->|related site| PLAN[(Channel plan<br/>SharePoint site URL)]
    PLAN -->|/sites/slug| PAGE
```

One row per SharePoint site: private and shared channels have their own sites, while standard channels share the team's site.

## Steps

```mermaid
flowchart TB
    F[1 · Get the image as a file<br/>check it, convert to JPG] --> DR[2 · Dry run<br/>every Keep/Add site of the team]
    DR --> EX{Site already<br/>has a row?}
    EX -->|yes| OW[Show it · overwrite only if asked]
    EX -->|no| AP
    OW --> AP[3 · Apply on yes<br/>base64 create or PATCH]
    AP --> VF[4 · Verify<br/>download each image,<br/>byte size must match]
```

---

[← Back to migration skills](../README.md) · **Nourhan Aly El-Deweek**
