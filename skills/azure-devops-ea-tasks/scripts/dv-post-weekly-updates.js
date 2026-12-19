/*
  Post the weekly updates (weekly_update.ps1 -> weekly-update-<date>.json) to Project Hub as project Updates.

  Run in a browser tab signed in to Project Hub's Dataverse (https://yourorg.crm.dynamics.com), with the JSON pasted
  in place of __UPDATES__ and APPLY = false first (dry run: checks every project and shows what would be created).
  Only after the user approves the preview, run again with APPLY = true.

  Writes table objectiv_updates ("Updates"): Update Title, Project, Update date, Update Details, Next MVP, Deadline, Link,
  plus what Project Hub's own "Generate > Weekly" fills: Leader (project's Leader Assigned), Critical Path (Yes when the
  project is Delayed, has late tasks or SPI < 0.9, else NO), and a first line "Status · Progress % (planned %) · SPI"
  read from the project at posting time.
  "Post to Teams" is always set to No: nothing is posted to Teams by this script.
  An update with the same title already on the project is skipped, so running it twice does not duplicate.
*/
(async (UPDATES, APPLY) => {
  const API = location.origin + '/api/data/v9.2/';
  const H = { Accept: 'application/json', 'Content-Type': 'application/json; charset=utf-8', 'OData-MaxVersion': '4.0', 'OData-Version': '4.0' };
  const get = async (u) => { const r = await fetch(API + u, { headers: { ...H, Prefer: 'odata.include-annotations="OData.Community.Display.V1.FormattedValue"' } }); if (!r.ok) throw new Error(u + ' -> ' + r.status + ' ' + (await r.text()).slice(0, 300)); return r.json(); };
  const T = 'objectiv_updates';
  const ent = await get(`EntityDefinitions(LogicalName='${T}')?$select=EntitySetName,PrimaryIdAttribute`);
  const rel = (await get(`EntityDefinitions(LogicalName='${T}')/ManyToOneRelationships?$select=ReferencingAttribute,ReferencingEntityNavigationPropertyName,ReferencedEntity`)).value
    .find((x) => x.ReferencingAttribute === 'project_project');
  if (!rel) throw new Error('objectiv_updates.project_project lookup not found');
  const proj = await get(`EntityDefinitions(LogicalName='${rel.ReferencedEntity}')?$select=EntitySetName,PrimaryIdAttribute,PrimaryNameAttribute`);
  const maxLen = {}; (await get(`EntityDefinitions(LogicalName='${T}')/Attributes/Microsoft.Dynamics.CRM.StringAttributeMetadata?$select=LogicalName,MaxLength`)).value.forEach((a) => { maxLen[a.LogicalName] = a.MaxLength; });
  const memo = {}; (await get(`EntityDefinitions(LogicalName='${T}')/Attributes/Microsoft.Dynamics.CRM.MemoAttributeMetadata?$select=LogicalName,MaxLength`)).value.forEach((a) => { maxLen[a.LogicalName] = a.MaxLength; memo[a.LogicalName] = 1; });
  const fmt = {}; (await get(`EntityDefinitions(LogicalName='${T}')/Attributes/Microsoft.Dynamics.CRM.DateTimeAttributeMetadata?$select=LogicalName,Format`)).value.forEach((a) => { fmt[a.LogicalName] = a.Format; });
  const cut = (col, v) => { if (v == null || v === '') return null; v = String(v); const m = maxLen[col]; return m && v.length > m ? v.slice(0, m - 4) + ' ...' : v; };
  const day = (col, d) => d ? (fmt[col] === 'DateOnly' ? d : d + 'T10:00:00Z') : null;
  const esc = (s) => String(s).replace(/'/g, "''");
  const out = [];
  for (const u of UPDATES) {
    const row = { code: u.code, project: u.epic_title, title: u.title };
    try {
      const p = await get(`${proj.EntitySetName}(${u.project})?$select=${proj.PrimaryNameAttribute},cr603_progress,project_plannedprogress,project_spi,cr603_projectstatus,_cr603_assigned_value`);
      row.hub_name = p[proj.PrimaryNameAttribute];
      // Project Hub's own figures (as in its "Generate > Weekly" update): status, progress vs planned, SPI, leader.
      const hubStatus = p['cr603_projectstatus@OData.Community.Display.V1.FormattedValue'] || '';
      const lateM = /^Status: Delayed - (\d+) task/.exec(u.details || '');
      const parts = ['Status: ' + (hubStatus || (lateM ? 'Delayed' : 'On track'))];
      if (p.cr603_progress != null) parts.push(`Progress ${Math.round(p.cr603_progress)}%` + (p.project_plannedprogress != null ? ` (planned ${Math.round(p.project_plannedprogress)}%)` : ''));
      if (p.project_spi != null) parts.push('SPI ' + Number(p.project_spi).toFixed(2));
      if (lateM) parts.push(`${lateM[1]} task(s) past due`);
      u.details = parts.join(' · ') + '\n' + String(u.details || '').replace(/^Status:[^\n]*\n?/, '');
      const delayed = /delay/i.test(hubStatus) || !!lateM || (p.project_spi != null && p.project_spi < 0.9);
      row.status = parts.join(' · ');
      const dup = await get(`${ent.EntitySetName}?$select=${ent.PrimaryIdAttribute}&$filter=_project_project_value eq ${u.project} and objectiv_newcolumn eq '${encodeURIComponent(esc(u.title))}'&$top=1`); // encode: titles with & broke the query
      if (dup.value.length) { row.result = 'skipped: already posted'; out.push(row); continue; }
      const body = { objectiv_newcolumn: cut('objectiv_newcolumn', u.title), project_updatedetails: cut('project_updatedetails', u.details), project_updatedate: day('project_updatedate', u.date),
        project_link: cut('project_link', u.link), project_posttoteams: false,
        project_criticalpath: delayed ? 819930000 : 819930001 }; // Yes when delayed, else NO
      if (p._cr603_assigned_value) { body['objectiv_Leader@odata.bind'] = `/systemusers(${p._cr603_assigned_value})`; row.leader = p['_cr603_assigned_value@OData.Community.Display.V1.FormattedValue']; }
      row.critical_path = delayed ? 'Yes' : 'NO';
      if (typeof u.next === 'string' && u.next) body.project_nextmvp = cut('project_nextmvp', u.next);
      if (typeof u.deadline === 'string' && u.deadline) body.project_deadline = day('project_deadline', u.deadline);
      body[rel.ReferencingEntityNavigationPropertyName + '@odata.bind'] = `/${proj.EntitySetName}(${u.project})`;
      row.details_chars = (body.project_updatedetails || '').length + (maxLen.project_updatedetails && u.details.length > maxLen.project_updatedetails ? ' (cut to fit ' + maxLen.project_updatedetails + ')' : '');
      if (!APPLY) { row.result = 'ok: would create'; row.details_head = (body.project_updatedetails || '').slice(0, 300); out.push(row); continue; }
      const r = await fetch(API + ent.EntitySetName, { method: 'POST', headers: H, body: JSON.stringify(body) });
      if (!r.ok) throw new Error(r.status + ' ' + (await r.text()).slice(0, 300));
      row.result = 'created'; row.id = (r.headers.get('OData-EntityId') || '').replace(/.*\(|\).*/g, '');
    } catch (e) { row.result = 'error: ' + e.message; }
    out.push(row);
  }
  return { mode: APPLY ? 'APPLIED' : 'DRY RUN (nothing saved)', table: ent.EntitySetName, created: out.filter((x) => x.result === 'created').length, rows: out };
})(__UPDATES__, false);
