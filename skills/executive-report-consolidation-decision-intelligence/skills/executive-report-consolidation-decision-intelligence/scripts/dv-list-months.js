// dv-list-months.js: run in a signed-in Dataverse tab (yourorg). Read-only.
// For one or more chosen executive (parent) reports, lists the months that have child submissions,
// with how many children submitted, so the user can pick the month the same way they pick the department.
// Input : window.ERG_MONTHS_IN = { parentKeys: ['<rpt_reportkey>', ...], lastN: 12 }   // lastN = months back from today to show
// Output: (also window.ERG_MONTHS) { parents: [{ key, name, totalChildren, months: [{ year, month, label, submitted, missing, coveragePct, isCurrent }] }] }
//   Months with 0 submissions inside the lastN window are included too (coverage 0%), so "nothing submitted" is visible rather than hidden.
const ERG_MONTHS_RUN = (async () => {
  const { parentKeys, lastN = 12 } = window.ERG_MONTHS_IN;
  const API = '/api/data/v9.2/', MB = 614781100, NAMES = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  const H = { Accept: 'application/json', 'OData-Version': '4.0', Prefer: 'odata.maxpagesize=5000' };
  const all = async u => { let r = [], n = API + u; while (n) { const j = await (await fetch(n, { headers: H })).json(); if (j.error) throw new Error(j.error.message); r = r.concat(j.value); n = j['@odata.nextLink']; } return r; };
  const q = s => encodeURIComponent(String(s).replace(/'/g, "''"));
  const now = new Date(), window_ = [];
  for (let i = 0; i < lastN; i++) { const d = new Date(now.getFullYear(), now.getMonth() - i, 1); window_.push({ year: d.getFullYear(), month: d.getMonth() + 1 }); }
  const out = { parents: [] };
  for (const key of parentKeys) {
    const p = (await all(`rpt_reportreferences?$select=rpt_reportreferenceid,rpt_reportname&$filter=rpt_reportkey eq '${q(key)}'`))[0];
    if (!p) { out.parents.push({ key, error: 'PARENT_NOT_FOUND' }); continue; }
    // collect leaf children (multi-level)
    const leaves = new Set(), seen = new Set();
    const walk = async id => { if (seen.has(id)) return; seen.add(id);
      const rels = await all(`mc_reportstreetables?$select=_mc_childreference_value&$filter=_mc_parentreference_value eq ${id} and statecode eq 0`);
      if (!rels.length && id !== p.rpt_reportreferenceid) { leaves.add(id); return; }
      for (const r of rels) if (r._mc_childreference_value) await walk(r._mc_childreference_value); };
    await walk(p.rpt_reportreferenceid);
    const ids = [...leaves], counts = {};
    for (let i = 0; i < ids.length; i += 40) {
      const f = ids.slice(i, i + 40).map(id => `_rpt_report_value eq ${id}`).join(' or ');
      for (const s of await all(`rpt_reportsubmissions?$select=_rpt_report_value,rpt_year,rpt_month&$filter=statecode eq 0 and (${f})`)) {
        if (!s.rpt_year || !s.rpt_month) continue;
        const k = s.rpt_year + '-' + (s.rpt_month - MB); (counts[k] ||= new Set()).add(s._rpt_report_value);
      }
    }
    const keys = new Set([...window_.map(m => m.year + '-' + m.month), ...Object.keys(counts)]);
    const months = [...keys].map(k => { const [y, m] = k.split('-').map(Number); const n = counts[k]?.size || 0;
      return { year: y, month: m, label: `${NAMES[m - 1]} ${y}`, submitted: n, missing: ids.length - n, coveragePct: ids.length ? Math.round(100 * n / ids.length) : 0,
        isCurrent: y === now.getFullYear() && m === now.getMonth() + 1 }; })
      .sort((a, b) => (b.year - a.year) || (b.month - a.month));
    out.parents.push({ key, name: p.rpt_reportname, totalChildren: ids.length, months });
  }
  window.ERG_MONTHS = out; return out;
})();
ERG_MONTHS_RUN;
