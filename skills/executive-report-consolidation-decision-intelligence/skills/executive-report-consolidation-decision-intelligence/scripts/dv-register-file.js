// dv-register-file.js: run in the signed-in Dataverse tab. The ONLY write the skill makes, and only after the user
// has confirmed the validation summary in chat (Step 2b). Registers one user-supplied file for a missing/late child.
// Input: window.ERG_REG = { childKey, year, month (1-12), week (1-5|null), file: <output of ERG_RESOLVE> }
// Output (window.ERG_REG_OUT): { ok, mode: 'NEW'|'ADD'|'SKIP', submissionKey, status, due, message }
// Rules:
//   - The child must be a live rpt_reportreference (not GE-TEST_) and must be in the tree under the parent being generated
//     (the skill checks that before calling).
//   - Skips if the same SharePoint item is already registered on any live submission.
//   - Reuses the child's submission for that year/month/week if it exists (adds the file), else creates one.
//   - Due date when a new submission is created: weekly = day 7n-1 of the month (W5 rolls into next month),
//     monthly = 5th of the next month. Status = Late if the file was created after the due date, else Submitted.
const ERG_REG_RUN = (async () => {
  const IN = window.ERG_REG, f = IN.file;
  const API = '/api/data/v9.2/', H = { Accept: 'application/json', 'Content-Type': 'application/json; charset=utf-8', 'OData-Version': '4.0' };
  const q = s => encodeURIComponent(String(s).replace(/'/g, "''"));
  const get = async u => { const j = await (await fetch(API + u, { headers: H })).json(); if (j.error) throw new Error(j.error.message); return j.value; };
  const post = async (set, b) => { const r = await fetch(API + set, { method: 'POST', headers: { ...H, Prefer: 'return=representation' }, body: JSON.stringify(b) }); const j = await r.json(); if (j.error) throw new Error(j.error.message); return j; };
  const out = window.ERG_REG_OUT = { ok: false };
  if (/^GE-TEST_/.test(IN.childKey)) { out.message = 'Test reports are not allowed.'; return out; }
  const R = (await get(`rpt_reportreferences?$select=rpt_reportreferenceid,rpt_reportname,_rpt_department_value,_rpt_region_value&$filter=rpt_reportkey eq '${q(IN.childKey)}' and statecode eq 0`))[0];
  if (!R) { out.message = 'Child report not found.'; return out; }
  const dup = await get(`rpt_submissionfiles?$select=rpt_submissionfileid&$filter=rpt_driveitemid eq '${q(f.itemId)}' and statecode eq 0`);
  if (dup.length) { Object.assign(out, { ok: true, mode: 'SKIP', message: 'This file is already registered.' }); return out; }
  const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][IN.month - 1];
  const wk = IN.week || null;
  const subs = await get(`rpt_reportsubmissions?$select=rpt_reportsubmissionid,rpt_submissionkey,rpt_week,rpt_duedate,rpt_status&$filter=_rpt_report_value eq ${R.rpt_reportreferenceid} and rpt_year eq ${IN.year} and rpt_month eq ${614781100 + IN.month} and statecode eq 0`);
  let s = subs.find(x => wk ? x.rpt_week === 614781300 + wk : !x.rpt_week) || (!wk && subs.length === 1 ? subs[0] : null);
  const iso = d => d.toISOString().slice(0, 10);
  let due = s && s.rpt_duedate;
  if (!s) {
    due = wk ? iso(new Date(Date.UTC(IN.year, IN.month - 1, 7 * wk - 1))) : iso(new Date(Date.UTC(IN.year, IN.month, 5)));
    const late = String(f.created).slice(0, 10) > due;
    const b = { rpt_submissionkey: `${IN.childKey}_${IN.year}_${MON}${wk ? '_W' + wk : ''}`, rpt_name: `${R.rpt_reportname} – ${MON}${wk ? ' W' + wk : ''} ${IN.year}`,
      rpt_year: IN.year, rpt_month: 614781100 + IN.month, rpt_status: late ? 614781403 : 614781402, rpt_filecount: 0, rpt_firstsubmittedon: f.created, rpt_duedate: due,
      'rpt_Report@odata.bind': `/rpt_reportreferences(${R.rpt_reportreferenceid})` };
    if (wk) b.rpt_week = 614781300 + wk;
    if (R._rpt_department_value) b['rpt_Department@odata.bind'] = `/cr603_chklst_departmentses(${R._rpt_department_value})`;
    if (R._rpt_region_value) b['rpt_Region@odata.bind'] = `/crd04_regionses(${R._rpt_region_value})`;
    s = await post('rpt_reportsubmissions', b); out.mode = 'NEW'; out.status = late ? 'Late' : 'Submitted';
  } else out.mode = 'ADD';
  const u = f.createdByEmail ? (await get(`systemusers?$select=systemuserid&$filter=internalemailaddress eq '${q(f.createdByEmail)}'`))[0] : null;
  const fb = { rpt_filename: f.name, rpt_fileurl: f.webUrl, rpt_folderpath: f.folderPath, rpt_library: 'Shared Documents', rpt_siteurl: f.site, rpt_driveid: f.driveId, rpt_driveitemid: f.itemId,
    rpt_submittedbyname: f.createdBy, rpt_submittedon: f.created, rpt_version: 1, rpt_action: out.mode === 'NEW' ? 614782201 : 614782203, rpt_filestatus: 614782102,
    'rpt_Submission@odata.bind': `/rpt_reportsubmissions(${s.rpt_reportsubmissionid})` };
  if (u) fb['rpt_SubmittedByUser@odata.bind'] = `/systemusers(${u.systemuserid})`;
  const nf = await post('rpt_submissionfiles', fb);
  const all = await get(`rpt_submissionfiles?$select=rpt_submissionfileid,rpt_submittedon&$filter=_rpt_submission_value eq ${s.rpt_reportsubmissionid} and statecode eq 0`);
  const latest = all.sort((a, b) => (a.rpt_submittedon < b.rpt_submittedon ? 1 : -1))[0] || nf;
  await fetch(API + `rpt_reportsubmissions(${s.rpt_reportsubmissionid})`, { method: 'PATCH', headers: H, body: JSON.stringify({ rpt_filecount: all.length, 'rpt_LatestFile@odata.bind': `/rpt_submissionfiles(${latest.rpt_submissionfileid})` }) });
  Object.assign(out, { ok: true, submissionKey: s.rpt_submissionkey || `${IN.childKey}_${IN.year}_${MON}${wk ? '_W' + wk : ''}`, due, message: `${out.mode === 'NEW' ? 'Created' : 'Added to'} the ${MON}${wk ? ' W' + wk : ''} ${IN.year} submission.` });
  return out;
})();
ERG_REG_RUN;
