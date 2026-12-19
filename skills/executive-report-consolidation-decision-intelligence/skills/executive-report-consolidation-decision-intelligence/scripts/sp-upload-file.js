// sp-upload-file.js: run in a signed-in SharePoint tab. Step 6 only, after the user said "Yes, publish".
// Uploads the generated executive report (.docx) to the parent report's own folder from rpt_reportreference.
// Defines:
//   window.ERG_UP_CHUNKS = []            push base64 chunks here first (the .docx is passed in pieces from the local file).
//     SharePoint's CSP blocks fetching localhost, so the bytes must be typed in: base64 the .docx in PowerShell, replace
//     runs of 12+ 'A' with ~N~, send pieces of about 5000 characters, check each piece's SHA-256 against PowerShell,
//     expand ~N~ back to 'A' x N, and compare the SHA-256 of the decoded bytes with Get-FileHash before uploading.
//   window.ERG_UPLOAD({ siteUrl, library, folderPath, fileName, conflict }) -> Promise<result>
//     siteUrl   : rpt_siteurl of the parent (e.g. https://.../sites/example-site)
//     library   : rpt_documentlibrary ("Documents" is treated as "Shared Documents"); default Shared Documents
//     folderPath: rpt_folderpath of the parent (created if it does not exist)
//     fileName  : e.g. "Strategy report - Nov 2026.docx"
//     conflict  : 'rename' (default, keeps any earlier version) | 'replace' | 'fail'
//   result: { ok, status, name, driveId, itemId, webUrl, site, folderPath, created, createdBy, createdByEmail, size, error }
//     status: UPLOADED | NO_ACCESS (401/403) | SITE_NOT_FOUND (404) | TOO_LARGE | ERROR
//   The result has the same shape as ERG_RESOLVE, so it can go straight into dv-register-file.js.
window.ERG_UP_CHUNKS = window.ERG_UP_CHUNKS || [];
window.ERG_UPLOAD = async function ({ siteUrl, library, folderPath, fileName, conflict = 'rename' }) {
  const A = { Accept: 'application/json' };
  const site = new URL(siteUrl).pathname.replace(/\/$/, '');
  const fail = (status, error) => ({ ok: false, status, error });
  try {
    const b64 = window.ERG_UP_CHUNKS.join('');
    const bin = atob(b64); const bytes = new Uint8Array(bin.length); for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    if (bytes.length > 4 * 1024 * 1024) return fail('TOO_LARGE', 'File is over 4 MB; upload it by hand and register it with Step 2b.');
    const dr = await fetch(`${site}/_api/v2.0/drives?$select=id,name,webUrl`, { headers: A });
    if (dr.status === 401 || dr.status === 403) return fail('NO_ACCESS', `No access to ${siteUrl}`);
    if (dr.status === 404) return fail('SITE_NOT_FOUND', `Site not found: ${siteUrl}`);
    const lib = (!library || /^documents$/i.test(library)) ? 'Shared Documents' : library;
    const drives = (await dr.json()).value || [];
    const drive = drives.find(d => decodeURIComponent(d.webUrl || '').endsWith('/' + lib)) || drives.find(d => d.name === 'Documents');
    if (!drive) return fail('ERROR', 'Document library not found on the site.');
    const path = [...String(folderPath || '').split('/').filter(Boolean), fileName].map(encodeURIComponent).join('/');
    let r = await fetch(`${site}/_api/v2.0/drives/${drive.id}/root:/${path}:/content?@microsoft.graph.conflictBehavior=${conflict}`,
      { method: 'PUT', headers: { ...A, 'Content-Type': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' }, body: bytes });
    if (r.status === 401 || r.status === 403) {
      // Some sites refuse the v2.0 PUT but accept the classic REST upload (tested on StrategyinnovationProjects).
      const N = { Accept: 'application/json;odata=nometadata' };
      const dg = await (await fetch(`${site}/_api/contextinfo`, { method: 'POST', headers: N })).json();
      const folder = `${site}/${lib}/${String(folderPath || '').split('/').filter(Boolean).join('/')}`;
      let name = fileName;
      if (conflict === 'rename') {
        const ex = await fetch(`${site}/_api/web/GetFileByServerRelativePath(decodedurl='${encodeURIComponent((folder + '/' + name).replace(/'/g, "''"))}')/Exists`, { headers: N });
        if (ex.ok && (await ex.json()).value) name = fileName.replace(/(\.[^.]+)$/, ` (${new Date().toISOString().slice(0, 16).replace(/[-:T]/g, '')})$1`);
      }
      const c = await fetch(`${site}/_api/web/GetFolderByServerRelativePath(decodedurl='${encodeURIComponent(folder.replace(/'/g, "''"))}')/Files/AddUsingPath(decodedurl='${encodeURIComponent(name.replace(/'/g, "''"))}',overwrite=${conflict === 'replace'})`,
        { method: 'POST', headers: { ...N, 'X-RequestDigest': dg.FormDigestValue }, body: bytes });
      if (c.status === 401 || c.status === 403) return fail('NO_ACCESS', `No write access to ${siteUrl}/${lib}/${folderPath}`);
      if (!c.ok) return fail('ERROR', `HTTP ${c.status}: ${(await c.text()).slice(0, 200)}`);
      const p2 = [...String(folderPath || '').split('/').filter(Boolean), name].map(encodeURIComponent).join('/');
      r = await fetch(`${site}/_api/v2.0/drives/${drive.id}/root:/${p2}`, { headers: A });
    }
    if (r.status === 409) return fail('ERROR', 'A file with this name already exists (conflict = fail).');
    if (!r.ok) return fail('ERROR', `HTTP ${r.status}: ${(await r.text()).slice(0, 200)}`);
    const it = await r.json();
    const p = it.parentReference || {};
    window.ERG_UP_CHUNKS = [];
    return { ok: true, status: 'UPLOADED', name: it.name, driveId: p.driveId || drive.id, itemId: it.id, webUrl: it.webUrl,
      site: siteUrl, folderPath: decodeURIComponent((p.path || '').replace(/^\/drives\/[^/]+\/root:?\/?/, '')),
      created: it.createdDateTime, createdBy: it.createdBy?.user?.displayName || '', createdByEmail: it.createdBy?.user?.email || '', size: it.size };
  } catch (e) { return fail('ERROR', e.message); }
};
// Read-only probe used before asking the user: can we see the parent's folder?
window.ERG_FOLDER_CHECK = async function ({ siteUrl, library, folderPath }) {
  const A = { Accept: 'application/json' };
  const site = new URL(siteUrl).pathname.replace(/\/$/, '');
  const dr = await fetch(`${site}/_api/v2.0/drives?$select=id,name,webUrl`, { headers: A });
  if (dr.status === 401 || dr.status === 403) return { ok: false, status: 'NO_ACCESS' };
  if (dr.status === 404) return { ok: false, status: 'SITE_NOT_FOUND' };
  const lib = (!library || /^documents$/i.test(library)) ? 'Shared Documents' : library;
  const drives = (await dr.json()).value || [];
  const drive = drives.find(d => decodeURIComponent(d.webUrl || '').endsWith('/' + lib)) || drives.find(d => d.name === 'Documents');
  if (!drive) return { ok: false, status: 'LIBRARY_NOT_FOUND' };
  const path = String(folderPath || '').split('/').filter(Boolean).map(encodeURIComponent).join('/');
  const r = await fetch(`${site}/_api/v2.0/drives/${drive.id}/root${path ? ':/' + path : ''}?$select=id,webUrl,folder`, { headers: A });
  if (r.status === 404) return { ok: true, status: 'FOLDER_WILL_BE_CREATED' };
  if (r.status === 401 || r.status === 403) return { ok: false, status: 'NO_ACCESS' };
  return r.ok ? { ok: true, status: 'FOLDER_OK', webUrl: (await r.json()).webUrl } : { ok: false, status: 'ERROR ' + r.status };
};
'ERG_UPLOAD ready';
