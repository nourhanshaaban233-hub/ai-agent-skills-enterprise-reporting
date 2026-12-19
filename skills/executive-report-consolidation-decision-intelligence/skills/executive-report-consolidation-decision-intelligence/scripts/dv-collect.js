// dv-collect.js — run in a signed-in Dataverse tab (https://yourorg.crm.dynamics.com/...)
// Input : window.ERG = { parentKey: '<rpt_reportkey of the executive (parent) report>', year: 2026, month: 11, week: null|1..5 }
//   week = null -> whole month (every submission of the month).
//   week = n    -> per child: (1) a submission with rpt_week = Wn; else (2) the month's (week-less) submission, keeping only
//                  files whose NAME marks week n (W1, W-1, Week 1, "W1_November", "H1_W1"...); else (3) MONTHLY_ONLY; else MISSING.
//   Extra leaf statuses for week mode: MONTHLY_ONLY_NO_WEEK_FILE (child reports monthly; no file for that week)
// Output: (also stored in window.ERG_DATA) {
//   parent, tree:[{relation,parent,child}], leaves:[{path,key,name,site,folder,status,submissions:[{...,files:[...]}]}],
//   problems:[...] }
// Leaf status values:
//   HAS_FILES                         -> has a submission for the month with >=1 file row
//   SUBMITTED_NO_FILE                 -> submission exists but no file row
//   MISSING_NO_SUBMISSION             -> child is in the tree but has no submission for the month
//   CHILD_REFERENCE_NOT_FOUND         -> tree row points to a reference that is gone / unreadable
// Problems (whole-run): PARENT_NOT_FOUND, NO_CHILDREN, CYCLE <key>, BROKEN_LINK <relation>
const ERG_RUN = (async () => {
  const { parentKey, year, month } = window.ERG; const week = window.ERG.week || null;
  const WEEK_BASE = 614781300; // rpt_week: 614781301=W1 ... 614781305=W5
  const weekRe = n => new RegExp(`(^|[^a-z0-9])w(ee)?k?\\s*[-_ ]?0?${n}([^0-9]|$)`, 'i');
  const MONTH_BASE = 614781100; // rpt_month: 614781101=Jan ... 614781112=Dec
  const API = '/api/data/v9.2/';
  const FV = '@OData.Community.Display.V1.FormattedValue';
  const H = { Accept: 'application/json', 'OData-Version': '4.0', Prefer: 'odata.include-annotations="OData.Community.Display.V1.FormattedValue",odata.maxpagesize=5000' };
  const g = async u => { const j = await (await fetch(API + u, { headers: H })).json(); if (j.error) throw new Error(u + ' -> ' + j.error.message); return j.value; };
  const q = s => encodeURIComponent(String(s).replace(/'/g, "''"));
  const REF = 'rpt_reportreferenceid,rpt_reportkey,rpt_reportname,rpt_siteurl,rpt_folderpath,statecode';
  const out = { parentKey, year, month, week, parent: null, tree: [], leaves: [], problems: [] };

  const p = (await g(`rpt_reportreferences?$select=${REF}&$filter=rpt_reportkey eq '${q(parentKey)}'`))[0];
  if (!p) { out.problems.push('PARENT_NOT_FOUND'); return out; }
  out.parent = { key: p.rpt_reportkey, name: p.rpt_reportname, site: p.rpt_siteurl, folder: p.rpt_folderpath };

  const seen = new Set();
  async function children(ref) {
    return g(`mc_reportstreetables?$select=mc_relationid,mc_childreportname&$filter=_mc_parentreference_value eq ${ref.rpt_reportreferenceid} and statecode eq 0&$expand=mc_ChildReference($select=${REF})`);
  }
  async function leaf(c, path) {
    let subs = await g(`rpt_reportsubmissions?$select=rpt_reportsubmissionid,rpt_submissionkey,rpt_status,rpt_week,rpt_duedate,rpt_firstsubmittedon,rpt_filecount,_rpt_latestfile_value&$filter=_rpt_report_value eq ${c.rpt_reportreferenceid} and rpt_year eq ${year} and rpt_month eq ${MONTH_BASE + month} and statecode eq 0`);
    let weekMode = null; // 'WEEK_SUBMISSION' | 'FILE_NAME' | null
    if (week) {
      const exact = subs.filter(s => s.rpt_week === WEEK_BASE + week);
      if (exact.length) { subs = exact; weekMode = 'WEEK_SUBMISSION'; }
      else { subs = subs.filter(s => !s.rpt_week); weekMode = 'FILE_NAME'; } // other weeks' submissions are not this week
    }
    const L = { path, key: c.rpt_reportkey, name: c.rpt_reportname, site: c.rpt_siteurl, folder: c.rpt_folderpath, submissions: [], status: '' };
    for (const s of subs) {
      const files = await g(`rpt_submissionfiles?$select=rpt_submissionfileid,rpt_filename,rpt_fileurl,rpt_driveid,rpt_driveitemid,rpt_filestatus,rpt_version,rpt_submittedon,rpt_submittedbyname&$filter=_rpt_submission_value eq ${s.rpt_reportsubmissionid} and statecode eq 0`);
      L.submissions.push({
        key: s.rpt_submissionkey, status: s['rpt_status' + FV], week: s['rpt_week' + FV] || null, due: s.rpt_duedate,
        firstSubmitted: s.rpt_firstsubmittedon, latestFileId: s._rpt_latestfile_value,
        files: files.map(f => ({ id: f.rpt_submissionfileid, name: f.rpt_filename, url: f.rpt_fileurl, driveId: f.rpt_driveid, itemId: f.rpt_driveitemid,
          fileStatus: f['rpt_filestatus' + FV], version: f.rpt_version, submittedOn: f.rpt_submittedon, by: f.rpt_submittedbyname, isLatest: f.rpt_submissionfileid === s._rpt_latestfile_value }))
      });
    }
    if (weekMode === 'FILE_NAME') {
      let anyMonthFile = false;
      for (const s of L.submissions) { if (s.files.length) anyMonthFile = true; s.files = s.files.filter(f => weekRe(week).test(f.name)); }
      L.submissions = L.submissions.filter(s => s.files.length);
      L.weekSource = 'file name';
      if (!L.submissions.length) { L.status = anyMonthFile || subs.length ? 'MONTHLY_ONLY_NO_WEEK_FILE' : 'MISSING_NO_SUBMISSION'; out.leaves.push(L); return; }
    } else if (weekMode === 'WEEK_SUBMISSION') L.weekSource = 'rpt_week';
    const nf = L.submissions.reduce((a, s) => a + s.files.length, 0);
    L.status = !subs.length ? 'MISSING_NO_SUBMISSION' : !nf ? 'SUBMITTED_NO_FILE' : 'HAS_FILES';
    out.leaves.push(L);
  }
  async function walk(ref, path) {
    if (seen.has(ref.rpt_reportreferenceid)) { out.problems.push('CYCLE ' + ref.rpt_reportkey); return true; }
    seen.add(ref.rpt_reportreferenceid);
    const rels = await children(ref);
    if (!rels.length) return false;
    for (const r of rels) {
      const c = r.mc_ChildReference;
      if (!c) {
        out.problems.push('BROKEN_LINK ' + r.mc_relationid);
        out.leaves.push({ path: [...path, r.mc_childreportname || '(unknown)'], key: null, name: r.mc_childreportname || '(unknown)', submissions: [], status: 'CHILD_REFERENCE_NOT_FOUND' });
        continue;
      }
      out.tree.push({ relation: r.mc_relationid, parent: ref.rpt_reportname, child: c.rpt_reportname });
      const hasKids = await walk(c, [...path, c.rpt_reportname]);
      if (!hasKids) await leaf(c, [...path, c.rpt_reportname]);
    }
    return true;
  }
  if (!(await walk(p, [p.rpt_reportname]))) out.problems.push('NO_CHILDREN');
  window.ERG_DATA = out;
  return out;
})();
ERG_RUN;
