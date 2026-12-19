// dv-list-reports.js — run in a signed-in Dataverse tab (yourorg). Read-only. LIVE data only.
// For ONE department (by id from dv-list-departments.js) lists ALL its active reports, then the EXECUTIVE ones only.
// Input : window.ERG_REPORTS_IN = { departmentId: '<guid>' | null (= no department), search: '<optional text in name/key>' }
// Output: (also window.ERG_REPORTS) {
//   department, total, byCategory: {Core Process: n, ...}, byFunction: {<function>: n},
//   all:       [{ key, name, category, function, frequency, site, folder }]            (every active report)
//   executive: [{ key, name, category, function, frequency, businessUnit, region,
//                 linkedChildren: <n children in mc_reportstreetable>, parentOf: <name it rolls up into or null>,
//                 lastSubmission: '<YYYY-Mon>' | null }] }                               (Outcome/Process Executive only)
const ERG_REPORTS_RUN = (async () => {
  const { departmentId = null, search = '' } = window.ERG_REPORTS_IN || {};
  const API = '/api/data/v9.2/', FV = '@OData.Community.Display.V1.FormattedValue', MB = 614781100;
  const MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  const H = { Accept: 'application/json', 'OData-Version': '4.0', Prefer: 'odata.include-annotations="OData.Community.Display.V1.FormattedValue",odata.maxpagesize=5000' };
  const all = async u => { let r = [], n = API + u; while (n) { const j = await (await fetch(n, { headers: H })).json(); if (j.error) throw new Error(j.error.message); r = r.concat(j.value); n = j['@odata.nextLink']; } return r; };
  const q = s => encodeURIComponent(String(s).replace(/'/g, "''"));
  let f = "statecode eq 0 and not startswith(rpt_reportkey,'GE-TEST_') and " + (departmentId ? `_rpt_department_value eq ${departmentId}` : '_rpt_department_value eq null');
  if (search) f += ` and (contains(rpt_reportname,'${q(search)}') or contains(rpt_reportkey,'${q(search)}'))`;
  const refs = await all(`rpt_reportreferences?$select=rpt_reportreferenceid,rpt_reportkey,rpt_reportname,rpt_reportcategory,rpt_frequency,rpt_siteurl,rpt_folderpath,_rpt_function_value,_rpt_businessunit_value,_rpt_region_value,_rpt_department_value&$filter=${f}`);
  // Executive = category Outcome/Process Executive, OR already a parent in mc_reportstreetable (some parents have no category set)
  const treeParents = new Set();
  for (let i = 0; i < refs.length; i += 40) {
    const fp = refs.slice(i, i + 40).map(r => `_mc_parentreference_value eq ${r.rpt_reportreferenceid}`).join(' or ');
    for (const t of await all(`mc_reportstreetables?$select=_mc_parentreference_value&$filter=statecode eq 0 and (${fp})`)) treeParents.add(t._mc_parentreference_value);
  }
  const isExec = r => r.rpt_reportcategory === 614780203 || r.rpt_reportcategory === 614780202 || treeParents.has(r.rpt_reportreferenceid);
  const ex = refs.filter(isExec), byCategory = {}, byFunction = {};
  for (const r of refs) { const c = r['rpt_reportcategory' + FV] || '(blank)', fn = r['_rpt_function_value' + FV] || '(no function)'; byCategory[c] = (byCategory[c] || 0) + 1; byFunction[fn] = (byFunction[fn] || 0) + 1; }
  // tree status + latest submission for executive reports
  const kids = {}, up = {};
  for (let i = 0; i < ex.length; i += 40) {
    const ids = ex.slice(i, i + 40).map(r => r.rpt_reportreferenceid);
    const fp = ids.map(id => `_mc_parentreference_value eq ${id}`).join(' or '), fc = ids.map(id => `_mc_childreference_value eq ${id}`).join(' or ');
    for (const t of await all(`mc_reportstreetables?$select=_mc_parentreference_value&$filter=statecode eq 0 and (${fp})`)) kids[t._mc_parentreference_value] = (kids[t._mc_parentreference_value] || 0) + 1;
    for (const t of await all(`mc_reportstreetables?$select=_mc_childreference_value,_mc_parentreference_value&$filter=statecode eq 0 and (${fc})`)) up[t._mc_childreference_value] = t['_mc_parentreference_value' + FV] || t._mc_parentreference_value;
  }
  const last = {};
  for (let i = 0; i < ex.length; i += 40) {
    const fs = ex.slice(i, i + 40).map(r => `_rpt_report_value eq ${r.rpt_reportreferenceid}`).join(' or ');
    for (const s of await all(`rpt_reportsubmissions?$select=_rpt_report_value,rpt_year,rpt_month&$filter=statecode eq 0 and (${fs})`)) {
      const k = s.rpt_year * 100 + (s.rpt_month - MB); if (!last[s._rpt_report_value] || k > last[s._rpt_report_value]) last[s._rpt_report_value] = k; }
  }
  const row = r => ({ key: r.rpt_reportkey, name: r.rpt_reportname, category: r['rpt_reportcategory' + FV] || null, function: r['_rpt_function_value' + FV] || null, frequency: r['rpt_frequency' + FV] || null, site: r.rpt_siteurl, folder: r.rpt_folderpath });
  const out = {
    department: refs[0]?.['_rpt_department_value' + FV] || (departmentId ? departmentId : '(no department)'), total: refs.length, byCategory, byFunction,
    all: refs.map(row).sort((a, b) => (a.function || '').localeCompare(b.function || '') || a.name.localeCompare(b.name)),
    executive: ex.map(r => ({ ...row(r), businessUnit: r['_rpt_businessunit_value' + FV] || null, region: r['_rpt_region_value' + FV] || null,
      linkedChildren: kids[r.rpt_reportreferenceid] || 0, parentOf: up[r.rpt_reportreferenceid] || null,
      lastSubmission: last[r.rpt_reportreferenceid] ? `${Math.floor(last[r.rpt_reportreferenceid] / 100)}-${MON[last[r.rpt_reportreferenceid] % 100 - 1]}` : null }))
      .sort((a, b) => b.linkedChildren - a.linkedChildren || a.name.localeCompare(b.name))
  };
  window.ERG_REPORTS = out; return out;
})();
ERG_REPORTS_RUN;
