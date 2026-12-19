// dv-list-weeks.js — run in a signed-in Dataverse tab (yourorg). Read-only.
// For chosen executive (parent) report(s) and ONE month, lists W1..W5 with per-week coverage, using the SAME rules as
// dv-collect.js week mode: a child counts for week n if it has a submission with rpt_week = Wn, or a week-less submission of
// that month with a file whose name marks week n.
// Input : window.ERG_WEEKS_IN = { parentKeys: ['<key>', ...], year: 2026, month: 10 }
// Output: (also window.ERG_WEEKS) { parents: [{ key, name, totalChildren, monthSubmitted, weeks: [
//            { week: 1, label: 'W1', withData, viaWeekSubmission, viaFileName, monthlyOnly, missing, coveragePct } ] }] }
//   monthlyOnly = children that submitted for the month but have no file for that week (they report monthly).
const ERG_WEEKS_RUN = (async () => {
  const { parentKeys, year, month } = window.ERG_WEEKS_IN;
  const API = '/api/data/v9.2/', MB = 614781100, WB = 614781300;
  const H = { Accept: 'application/json', 'OData-Version': '4.0', Prefer: 'odata.maxpagesize=5000' };
  const all = async u => { let r = [], n = API + u; while (n) { const j = await (await fetch(n, { headers: H })).json(); if (j.error) throw new Error(j.error.message); r = r.concat(j.value); n = j['@odata.nextLink']; } return r; };
  const q = s => encodeURIComponent(String(s).replace(/'/g, "''"));
  const weekRe = n => new RegExp(`(^|[^a-z0-9])w(ee)?k?\\s*[-_ ]?0?${n}([^0-9]|$)`, 'i');
  const out = { year, month, parents: [] };
  for (const key of parentKeys) {
    const p = (await all(`rpt_reportreferences?$select=rpt_reportreferenceid,rpt_reportname&$filter=rpt_reportkey eq '${q(key)}'`))[0];
    if (!p) { out.parents.push({ key, error: 'PARENT_NOT_FOUND' }); continue; }
    const leaves = new Set(), seen = new Set();
    const walk = async id => { if (seen.has(id)) return; seen.add(id);
      const rels = await all(`mc_reportstreetables?$select=_mc_childreference_value&$filter=_mc_parentreference_value eq ${id} and statecode eq 0`);
      if (!rels.length && id !== p.rpt_reportreferenceid) { leaves.add(id); return; }
      for (const r of rels) if (r._mc_childreference_value) await walk(r._mc_childreference_value); };
    await walk(p.rpt_reportreferenceid);
    const ids = [...leaves], byChild = {};
    for (let i = 0; i < ids.length; i += 40) {
      const f = ids.slice(i, i + 40).map(id => `_rpt_report_value eq ${id}`).join(' or ');
      for (const s of await all(`rpt_reportsubmissions?$select=rpt_reportsubmissionid,_rpt_report_value,rpt_week&$filter=statecode eq 0 and rpt_year eq ${year} and rpt_month eq ${MB + month} and (${f})`))
        (byChild[s._rpt_report_value] ||= []).push({ id: s.rpt_reportsubmissionid, week: s.rpt_week ? s.rpt_week - WB : null, files: [] });
    }
    const subIds = Object.values(byChild).flat().filter(s => s.week === null);
    for (let i = 0; i < subIds.length; i += 40) {
      const f = subIds.slice(i, i + 40).map(s => `_rpt_submission_value eq ${s.id}`).join(' or ');
      for (const fl of await all(`rpt_submissionfiles?$select=rpt_filename,_rpt_submission_value&$filter=statecode eq 0 and (${f})`))
        subIds.find(s => s.id === fl._rpt_submission_value).files.push(fl.rpt_filename);
    }
    const weeks = [1, 2, 3, 4, 5].map(n => {
      let viaWeek = 0, viaName = 0, monthlyOnly = 0;
      for (const id of ids) {
        const subs = byChild[id] || [];
        if (subs.some(s => s.week === n)) viaWeek++;
        else if (subs.some(s => s.week === null && s.files.some(fn => weekRe(n).test(fn)))) viaName++;
        else if (subs.some(s => s.week === null)) monthlyOnly++;
      }
      const withData = viaWeek + viaName;
      return { week: n, label: 'W' + n, withData, viaWeekSubmission: viaWeek, viaFileName: viaName, monthlyOnly, missing: ids.length - withData - monthlyOnly, coveragePct: ids.length ? Math.round(100 * withData / ids.length) : 0 };
    });
    out.parents.push({ key, name: p.rpt_reportname, totalChildren: ids.length, monthSubmitted: Object.keys(byChild).length, weeks });
  }
  window.ERG_WEEKS = out; return out;
})();
ERG_WEEKS_RUN;
