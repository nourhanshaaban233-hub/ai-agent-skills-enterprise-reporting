---
name: site-hero-images
description: Put a banner image behind the uploader bar on department homepages (Live) - one shpoint_sharepointsitesinformation row per SharePoint site of a team, with shpoint_siteimage. Use when the user sends banner images for Finance / HR / CG / other sites.
---

# Homepage hero images (Live)

Load `dataverse-migration-rules` first. The script is `PDL\scripts\img_upload.py`. Verify with `img_verify.py`.

## How the page finds the image
- The Department Page API (`/api/sites/{slug}/profile` and `/image`) reads `shpoint_sharepointsitesinformation`.
- A row belongs to a site through `shpoint_relatedsite` → `and_teamschannelplan.and_sharepointsiteurl` → the `/sites/<slug>` part.
- Each SharePoint site needs one row. Private and shared channels have their own sites. Standard channels share the team's site.

## Steps
1. **Get the image as a FILE.** Pictures pasted into chat can't be uploaded; ask the user to save them (for example `Downloads\hr.jpeg`).
   - Look at each file to confirm it's the right banner.
   - Convert to JPG with Windows imaging (`System.Windows.Media.Imaging`, PresentationCore), because Pillow isn't installed and Dataverse may refuse WebP. Save to `PDL\site_images\<Name>.jpg`.
2. **Dry run:** set `IMG_TEAMS="Team A=File.jpg;Team B=Other.jpg"` and run `python -u img_upload.py`. It lists every Keep/Add site of those teams and the plan each row links to.
   - It stops on sites that already have a row. Show those to the user; with `IMG_OVERWRITE=1` their image is replaced.
   - The team name in Live may differ, e.g. "HR" (was "HR - Central"). Finance's main site slug is `finance35`.
3. **Ask, then run with `--apply`.** The image is sent as base64 in `shpoint_siteimage` (create or PATCH). Log: `PDL\site_images\apply_log.csv`.
4. **Verify:** `python -u img_verify.py` downloads every image (`$value?size=full`) and prints its byte size, which must equal the file. Then rebuild the change log.

## State (29 Oct 2026)
There are 17 rows in Live:

| Banner | Rows |
|---|---|
| Finance (finance35 + 8 private/shared sites; 13 Archive-only Finance sites left out by the user) | 9 |
| HR (strategichr, group leadership committee, HR Section - HR, hrventure, HR Section - HR Business Unit A) | 5 |
| Clinical Governance (existing "CG" / "CGG" rows overwritten) | 2 |
| Transformation | 1 |
