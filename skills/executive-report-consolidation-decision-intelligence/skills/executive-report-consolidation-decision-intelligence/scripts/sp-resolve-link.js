// sp-resolve-link.js: run in a signed-in SharePoint tab. Resolves a file link the user pasted for a missing report.
// Defines window.ERG_RESOLVE(url) -> { ok, name, driveId, itemId, webUrl, site, folderPath, created, createdBy, createdByEmail, size, period }
//   url: a sharing link (https://…/:x:/s/… or :w:/r/…), a Doc.aspx?sourcedoc= link, or a plain file URL.
//   period: what the FILE NAME says: { month: 1..12 | null, monthName, week: 1..5 | null, year | null }.
// Read-only. The file content can then be read with sp-read-files.js (ERG_READ) to confirm the period when the name is silent.
window.ERG_RESOLVE = async function (url) {
  const A = { Accept: 'application/json' };
  const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
  const enc = u => 'u!' + btoa(unescape(encodeURIComponent(u))).replace(/=+$/, '').replace(/\//g, '_').replace(/\+/g, '-');
  let item = null;
  try {
    let r = await fetch(`/_api/v2.0/shares/${enc(url)}/driveItem?$select=id,name,webUrl,size,createdDateTime,createdBy,parentReference,file`, { headers: A });
    if (r.ok) item = await r.json();
    if (!item) { // plain path URL: /sites/<site>/Shared Documents/<path>
      const m = decodeURIComponent(url.split('?')[0]).match(/sharepoint\.com(\/sites\/[^/]+)\/(Shared Documents|Documents)\/(.+)$/i);
      if (m) {
        const drv = (await (await fetch(`${m[1]}/_api/v2.0/drives?$select=id,name`, { headers: A })).json()).value.find(d => d.name === 'Documents');
        r = await fetch(`${m[1]}/_api/v2.0/drives/${drv.id}/root:/${m[3].split('/').map(encodeURIComponent).join('/')}?$select=id,name,webUrl,size,createdDateTime,createdBy,parentReference,file`, { headers: A });
        if (r.ok) item = await r.json();
      }
    }
  } catch (e) { return { ok: false, error: e.message }; }
  if (!item || !item.id) return { ok: false, error: 'Link could not be opened (wrong link, deleted file, or no access).' };
  if (!item.file) return { ok: false, error: 'The link points to a folder, not a file. Ask for the file link.' };
  const p = item.parentReference || {};
  const siteMatch = (item.webUrl || '').match(/(https:\/\/[^/]+\/sites\/[^/]+)/i);
  const folderPath = decodeURIComponent((p.path || '').replace(/^\/drives\/[^/]+\/root:?\/?/, ''));
  const n = item.name || '';
  const mi = MONTHS.findIndex(m => new RegExp(`(^|[^a-z])${m}(uary|ruary|ch|il|e|y|ust|tember|ober|ember)?([^a-z]|$)`, 'i').test(n));
  const wk = (n.match(/(?:^|[^a-z0-9])w(?:ee)?k?\s*[-_ ]?0?([1-5])(?![0-9])/i) || n.match(/week[- ]?([1-5])/i) || [])[1];
  const yr = (n.match(/20\d{2}/) || [])[0];
  return {
    ok: true, name: n, driveId: p.driveId, itemId: item.id, webUrl: item.webUrl, site: siteMatch ? siteMatch[1] : '',
    folderPath, created: item.createdDateTime, createdBy: item.createdBy?.user?.displayName || '', createdByEmail: item.createdBy?.user?.email || '',
    size: item.size, period: { month: mi >= 0 ? mi + 1 : null, monthName: mi >= 0 ? MONTHS[mi] : null, week: wk ? +wk : null, year: yr ? +yr : null }
  };
};
'ERG_RESOLVE ready';
