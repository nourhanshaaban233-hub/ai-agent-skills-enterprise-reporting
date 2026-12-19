// dv-user-scope.js: run in the signed-in Dataverse tab BEFORE the listings. Decides which reports the signed-in user may see.
// STATUS: kept but NOT USED. SKILL.md Step 0a is turned off, so every user sees the same full list. Re-enable it in SKILL.md only.
// Output: window.ERG_SCOPE = { mode: 'ALL' | 'SCOPED', reason, user: {name, department, position, function}, departments: [...] }
//         window.ERG_CAN_SEE(parentKey) -> Promise<{ok, why}> for one executive (parent) report.
// Rules (agreed with the business, 2026-11-06):
//   1. No hr_employee row for the signed-in user            -> ALL (show everything).
//   2. See-all roles -> ALL: department Strategy; function or position "SMO"; C-level positions
//      (CEO, COO, CFO, CIO, CTO, Chief…, Chairman, Chief Of Staff).
//   3. Otherwise SCOPED by DEPARTMENT only: the user's own hr_department, plus the departments of everyone
//      below the user on the direct-manager line (cr18c_directmanager, followed down recursively).
//   4. Group-level executive reports (no department, or children spanning more than one department) are visible
//      only to ALL users and to the group-level manager of the report's department: a Director/Head/Manager whose
//      position names the department with "Group" (e.g. "Group Strategy Director") or names the report's subject
//      (e.g. "Business Unit A Operation Director" for "Business Unit A Report").
const ERG_SCOPE_RUN = (async () => {
  const API = '/api/data/v9.2/', FV = '@OData.Community.Display.V1.FormattedValue';
  const H = { Accept: 'application/json', 'OData-Version': '4.0', Prefer: 'odata.include-annotations="OData.Community.Display.V1.FormattedValue",odata.maxpagesize=5000' };
  const g = async u => { const j = await (await fetch(API + u, { headers: H })).json(); if (j.error) throw new Error(j.error.message); return j.value; };
  const SEL = 'hr_employeeid,hr_department,hr_function,hr_position,hr_section,_cr18c_directmanager_value,_hr_user_value';
  // window.ERG_SCOPE_AS = '<work email>' previews another user's scope (testing only; the data access is still yours).
  const as = window.ERG_SCOPE_AS;
  const me = as ? null : (await (await fetch(API + 'WhoAmI', { headers: H })).json()).UserId;
  const emp = (await g(`hr_employees?$select=${SEL}&$filter=` + (as ? `hr_useremail eq '${String(as).replace(/'/g, "''")}'` : `_hr_user_value eq ${me}`)))[0];
  const S = window.ERG_SCOPE = { mode: 'ALL', reason: '', user: null, departments: [] };
  if (!emp) { S.reason = 'No employee profile for the signed-in user: showing everything.'; return S; }
  S.user = { name: emp['_hr_user_value' + FV] || '', department: emp.hr_department || '', position: emp.hr_position || '', function: emp.hr_function || '' };
  const pos = emp.hr_position || '';
  const cLevel = /\b(CEO|COO|CFO|CIO|CTO|CMO)\b|\bchief\b|chairman/i.test(pos);
  const smo = /\bSMO\b/i.test(emp.hr_function || '') || /\bSMO\b/i.test(pos);
  if (/^strategy$/i.test(emp.hr_department || '') || smo || cLevel) {
    S.reason = cLevel ? 'C-level role: all reports.' : smo ? 'SMO role: all reports.' : 'Strategy department: all reports.'; return S;
  }
  // department + everyone below on the direct-manager line
  const depts = new Set([emp.hr_department].filter(Boolean)); let frontier = [emp.hr_employeeid]; const seen = new Set(frontier);
  for (let depth = 0; depth < 10 && frontier.length; depth++) {
    const next = [];
    for (let i = 0; i < frontier.length; i += 40) {
      const f = frontier.slice(i, i + 40).map(id => `_cr18c_directmanager_value eq ${id}`).join(' or ');
      for (const e of await g(`hr_employees?$select=hr_employeeid,hr_department&$filter=${f}`)) {
        if (e.hr_department) depts.add(e.hr_department);
        if (!seen.has(e.hr_employeeid)) { seen.add(e.hr_employeeid); next.push(e.hr_employeeid); }
      }
    }
    frontier = next;
  }
  S.mode = 'SCOPED'; S.departments = [...depts].sort();
  S.reason = `Department scope: ${S.departments.join(', ')} (own department plus teams on the manager line).`;
  // Group-level manager: a Director/Head/Manager whose position names the report's department ("Group Strategy Director")
  // or the report's subject ("Business Unit A Operation Director" for "Business Unit A Report"). Department alone is not enough.
  S._isGroupManagerOf = async (dept, reportName) => {
    const p = pos.toLowerCase();
    if (!/(director|head|manager)/i.test(pos)) return false;
    if (dept && /\bgroup\b/i.test(pos) && p.includes(dept.toLowerCase())) return true;
    const generic = /^(report|reports|executive|group|monthly|weekly|conclusion|management|w\d|h\d|na|the|and|of)$/i;
    return String(reportName || '').split(/[^A-Za-z]+/).filter(w => w.length > 2 && !generic.test(w)).some(w => new RegExp(`\\b${w}\\b`, 'i').test(pos));
  };
  return S;
})();
window.ERG_CAN_SEE = async parentKey => {
  const S = await ERG_SCOPE_RUN; if (S.mode === 'ALL') return { ok: true, why: S.reason };
  const API = '/api/data/v9.2/', FV = '@OData.Community.Display.V1.FormattedValue';
  const H = { Accept: 'application/json', Prefer: 'odata.include-annotations="OData.Community.Display.V1.FormattedValue"' };
  const g = async u => (await (await fetch(API + u, { headers: H })).json()).value || [];
  const q = s => encodeURIComponent(String(s).replace(/'/g, "''"));
  const p = (await g(`rpt_reportreferences?$select=rpt_reportreferenceid,rpt_reportname,_rpt_department_value&$filter=rpt_reportkey eq '${q(parentKey)}'`))[0];
  if (!p) return { ok: false, why: 'Report not found' };
  const dept = p['_rpt_department_value' + FV] || '';
  // children departments (walk the tree, active rows only)
  const kidDepts = new Set(); const seen = new Set([p.rpt_reportreferenceid]); let frontier = [p.rpt_reportreferenceid];
  for (let d = 0; d < 6 && frontier.length; d++) {
    const next = [];
    const lists = await Promise.all(frontier.map(id => g(`mc_reportstreetables?$select=_mc_childreference_value&$filter=_mc_parentreference_value eq ${id} and statecode eq 0&$expand=mc_ChildReference($select=rpt_reportreferenceid,_rpt_department_value)`)));
    for (const r of lists.flat()) {
      const c = r.mc_ChildReference; if (!c || seen.has(c.rpt_reportreferenceid)) continue; seen.add(c.rpt_reportreferenceid); next.push(c.rpt_reportreferenceid);
      const cd = c['_rpt_department_value' + FV]; if (cd) kidDepts.add(cd);
    }
    frontier = next;
  }
  const groupLevel = !dept || [...kidDepts].some(x => x !== dept);
  if (groupLevel) {
    const ok = await S._isGroupManagerOf(dept, p.rpt_reportname);
    return { ok, why: ok ? `Group-level report; you are the group-level manager of ${dept}.` : `Group-level report (${dept || 'no department'}; children span ${kidDepts.size} departments): group-level manager only.` };
  }
  const ok = S.departments.some(x => x.toLowerCase() === dept.toLowerCase());
  return { ok, why: ok ? `In your department scope (${dept}).` : `Outside your department scope (${dept}).` };
};
ERG_SCOPE_RUN;
