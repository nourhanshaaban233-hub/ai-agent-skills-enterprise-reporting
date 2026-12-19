// dv-list-departments.js — run in a signed-in Dataverse tab (yourorg). Read-only. LIVE data only.
// Lists EVERY department that has active reports in rpt_reportreference (GE-TEST_ test rows are always excluded),
// with counts, so the user picks the department(s) first.
// Output (also window.ERG_DEPTS): { departments: [{ id, name, reports, executive, executiveLinked }] }
//   executive        = active reports with rpt_reportcategory Outcome Executive (614780203) or Process Executive (614780202)
//   executiveLinked  = how many of those already have children in mc_reportstreetable (mc_parentreference set)
const ERG_DEPTS_RUN = (async () => {
  const API = '/api/data/v9.2/', FV = '@OData.Community.Display.V1.FormattedValue';
  const H = { Accept: 'application/json', 'OData-Version': '4.0', Prefer: 'odata.include-annotations="OData.Community.Display.V1.FormattedValue",odata.maxpagesize=5000' };
  const all = async u => { let r = [], n = API + u; while (n) { const j = await (await fetch(n, { headers: H })).json(); if (j.error) throw new Error(j.error.message); r = r.concat(j.value); n = j['@odata.nextLink']; } return r; };
  const refs = await all("rpt_reportreferences?$select=rpt_reportreferenceid,rpt_reportcategory,_rpt_department_value&$filter=statecode eq 0 and not startswith(rpt_reportkey,'GE-TEST_')");
  const parents = new Set((await all('mc_reportstreetables?$select=_mc_parentreference_value&$filter=statecode eq 0 and _mc_parentreference_value ne null')).map(r => r._mc_parentreference_value));
  const dep = {};
  for (const r of refs) {
    const id = r._rpt_department_value || 'none', name = r['_rpt_department_value' + FV] || '(no department)';
    const d = dep[id] ??= { id: r._rpt_department_value || null, name, reports: 0, executive: 0, executiveLinked: 0 };
    d.reports++;
    // executive = Outcome/Process Executive category, or already a parent in the tree (some parents have no category)
    if (r.rpt_reportcategory === 614780203 || r.rpt_reportcategory === 614780202 || parents.has(r.rpt_reportreferenceid)) { d.executive++; if (parents.has(r.rpt_reportreferenceid)) d.executiveLinked++; }
  }
  const out = { departments: Object.values(dep).sort((a, b) => b.executive - a.executive || b.reports - a.reports) };
  window.ERG_DEPTS = out; return out;
})();
ERG_DEPTS_RUN;
