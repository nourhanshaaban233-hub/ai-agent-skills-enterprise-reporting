// sp-read-files.js: run in a signed-in SharePoint tab (https://contoso.sharepoint.com/...)
// Defines:
//   window.ERG_READ(files)            files = [{ id, name, driveId, itemId }]
//       Downloads each file into memory (nothing is saved to disk), extracts the text, and stores it in window.ERG_TEXT[id].
//       Returns [{ id, name, status, chars }].
//       status: OK | EMPTY | NOT_FOUND (404) | NO_ACCESS (401/403) | UNSUPPORTED (.mp4/.pdf/images...)
//               | ENCRYPTED (Purview/MIP sensitivity label: reported as "Encrypted: not read")
//               | LEGACY_BINARY (old .xls/.doc) | ERROR <msg>
//   window.ERG_EXTRACT(id, max=8000)  Returns the useful part of a file for consolidation, capped at max chars:
//       xlsx: visible sheets only, skipping the boilerplate "* Ref" sheets. Conclusion/Executive/Dashboard/Update sheets come first.
//             Each row is written as "v1 | v2 | ..." without cell refs, and Excel date serials in date-like columns become ISO dates.
//       docx/pptx: text from the top (executive conclusions are written first).
//   window.ERG_TABS(id)               Tab index of a workbook: [{ name, hidden, rows, chars, kind }] where kind is a guess
//       (conclusion | dashboard | achievement | pl | plan | pipeline | hiring | events | raw | ref | other). Read EVERY tab
//       that isn't ref/hidden-empty; list them all in Appendix B as read or skipped.
//   window.ERG_SHEET(id, name, offset=0, max=12000)  One tab's text, paged: returns { text, next } (next = offset for the
//       following page, or null when the tab is done). Use this instead of ERG_EXTRACT so no tab is truncated.
//   window.ERG_SUMMARY(id, name, { headerRow, groupBy })  For raw data tabs (case lists, lead lists, transactions):
//       detects the header row, returns { rows, columns, totals: {col: sum}, groups: {value: {count, sums}} }.
//       groupBy = a column header (e.g. "Country"). Use it to summarise a raw file instead of only listing it.
//   window.ERG_FIND(id, pattern, { tabs, max, width })  Search a large tab for the rows that matter (zero lines, owners,
//       pending approvals, a country, a KPI) instead of reading it end to end. Returns [{ tab, header, row }].
// Tags are matched by local name, so the namespace prefix doesn't matter (some workbooks use x:sheet, x:row, and so on).
window.ERG_TEXT = window.ERG_TEXT || {};
window.ERG_SHEETS = window.ERG_SHEETS || {};
(function () {
  const P = new DOMParser();
  const T = (node, t) => [...node.getElementsByTagNameNS('*', t)];
  async function unzip(buf) {
    const dv = new DataView(buf.buffer); let e = buf.length - 22;
    while (e > 0 && dv.getUint32(e, true) !== 0x06054b50) e--;
    if (e <= 0) throw new Error('not a zip (old .xls/.doc?)');
    let n = dv.getUint16(e + 10, true), p = dv.getUint32(e + 16, true); const f = {};
    for (let i = 0; i < n; i++) {
      const m = dv.getUint16(p + 10, true), cs = dv.getUint32(p + 20, true), fl = dv.getUint16(p + 28, true), el = dv.getUint16(p + 30, true), cl = dv.getUint16(p + 32, true), lo = dv.getUint32(p + 42, true);
      const name = new TextDecoder().decode(buf.slice(p + 46, p + 46 + fl)); p += 46 + fl + el + cl;
      if (!/\.(xml|rels)$/.test(name)) continue;
      const ds = lo + 30 + dv.getUint16(lo + 26, true) + dv.getUint16(lo + 28, true), data = buf.slice(ds, ds + cs);
      f[name] = m === 0 ? new TextDecoder().decode(data) : await new Response(new Blob([data]).stream().pipeThrough(new DecompressionStream('deflate-raw'))).text();
    }
    return f;
  }
  const serial = v => { const d = new Date(Date.UTC(1899, 11, 30) + Math.round(+v) * 864e5); return d.toISOString().slice(0, 10); };
  function xlsx(f) {
    const ss = f['xl/sharedStrings.xml'] ? T(P.parseFromString(f['xl/sharedStrings.xml'], 'text/xml'), 'si').map(s => T(s, 't').map(t => t.textContent).join('')) : [];
    const rm = {}; for (const r of T(P.parseFromString(f['xl/_rels/workbook.xml.rels'], 'text/xml'), 'Relationship')) rm[r.getAttribute('Id')] = r.getAttribute('Target');
    const sheets = [];
    for (const s of T(P.parseFromString(f['xl/workbook.xml'], 'text/xml'), 'sheet')) {
      const rid = s.getAttribute('r:id') || [...s.attributes].find(a => a.localName === 'id')?.value;
      const path = 'xl/' + (rm[rid] || '').replace(/^\/?xl\//, ''); if (!f[path]) continue;
      const name = s.getAttribute('name'), hidden = !!s.getAttribute('state') && s.getAttribute('state') !== 'visible';
      const rows = [], grid = []; let dateCols = new Set();
      for (const r of T(P.parseFromString(f[path], 'text/xml'), 'row')) {
        const cells = [], byCol = {};
        for (const c of T(r, 'c')) {
          const t = c.getAttribute('t'); const v = T(c, 'v')[0]?.textContent ?? T(c, 't').map(x => x.textContent).join('');
          if (v === '' || v == null) continue;
          const col = (c.getAttribute('r') || '').replace(/\d+/g, '');
          let val = t === 's' ? ss[+v] : v;
          if (t === 's' && /date|due|deadline|last progress/i.test(val)) dateCols.add(col);
          if (t !== 's' && t !== 'str' && t !== 'inlineStr') {
            if (dateCols.has(col) && /^\d{5}(\.\d+)?$/.test(val) && +val > 40000 && +val < 60000) val = serial(val);
            else if (/^-?\d+\.\d{5,}(E-?\d+)?$/i.test(val)) val = String(+(+val).toFixed(4));
          }
          val = String(val).replace(/\s+/g, ' ').trim(); if (val) { cells.push(val); byCol[col] = val; }
        }
        if (cells.length) { rows.push(cells.join(' | ')); grid.push(byCol); }
      }
      sheets.push({ name, hidden, text: rows.join('\n'), grid });
    }
    return sheets;
  }
  function docx(f) {
    const body = T(P.parseFromString(f['word/document.xml'], 'text/xml'), 'body')[0]; let out = '';
    for (const el of [...body.children]) {
      if (el.localName === 'p') { const t = T(el, 't').map(x => x.textContent).join(''); if (t.trim()) out += t + '\n'; }
      else if (el.localName === 'tbl') { out += '[table]\n'; for (const tr of T(el, 'tr')) out += T(tr, 'tc').map(tc => T(tc, 't').map(x => x.textContent).join(' ').trim()).join(' | ') + '\n'; out += '[/table]\n'; }
    }
    return out;
  }
  function pptx(f) {
    return Object.keys(f).filter(k => /^ppt\/slides\/slide\d+\.xml$/.test(k)).sort((a, b) => +a.match(/\d+/)[0] - +b.match(/\d+/)[0])
      .map(k => `### Slide ${k.match(/\d+/)[0]}\n` + T(P.parseFromString(f[k], 'text/xml'), 'p').map(p => T(p, 't').map(t => t.textContent).join('')).filter(Boolean).join('\n')).join('\n');
  }
  window.ERG_READ = async function (files) {
    const res = [];
    for (const file of files) {
      const ext = (file.name.split('.').pop() || '').toLowerCase();
      try {
        if (['html', 'htm'].includes(ext)) { // HTML reports: visible text only (scripts/styles dropped)
          const r0 = await fetch(`/_api/v2.0/drives/${file.driveId}/items/${file.itemId}/content`);
          if (!r0.ok) { res.push({ id: file.id, name: file.name, status: r0.status === 404 ? 'NOT_FOUND' : r0.status === 403 ? 'NO_ACCESS' : 'ERROR HTTP ' + r0.status, chars: 0 }); continue; }
          const d = new DOMParser().parseFromString(await r0.text(), 'text/html'); d.querySelectorAll('script,style,noscript').forEach(n => n.remove());
          const text = (d.body?.innerText || d.body?.textContent || '').replace(/\n{3,}/g, '\n\n').trim();
          window.ERG_TEXT[file.id] = text; res.push({ id: file.id, name: file.name, status: text ? 'OK' : 'EMPTY', chars: text.length }); continue;
        }
        if (!['xlsx', 'xlsm', 'docx', 'pptx', 'txt', 'csv', 'md'].includes(ext)) { res.push({ id: file.id, name: file.name, status: 'UNSUPPORTED', chars: 0 }); continue; }
        const r = await fetch(`/_api/v2.0/drives/${file.driveId}/items/${file.itemId}/content`);
        if (r.status === 404) { res.push({ id: file.id, name: file.name, status: 'NOT_FOUND', chars: 0 }); continue; }
        if (r.status === 401 || r.status === 403) { res.push({ id: file.id, name: file.name, status: 'NO_ACCESS', chars: 0 }); continue; }
        if (!r.ok) { res.push({ id: file.id, name: file.name, status: 'ERROR HTTP ' + r.status, chars: 0 }); continue; }
        const buf = new Uint8Array(await r.arrayBuffer());
        // OLE container (D0 CF 11 E0) with a "DataSpaces" stream = Purview/MIP sensitivity-label encryption.
        if (buf[0] === 0xd0 && buf[1] === 0xcf && buf[2] === 0x11 && buf[3] === 0xe0) {
          const enc = new TextDecoder('utf-16le').decode(buf.slice(0, 65536)).includes('DataSpaces') || new TextDecoder('utf-16le').decode(buf).includes('DataSpaces');
          res.push({ id: file.id, name: file.name, status: enc ? 'ENCRYPTED' : 'LEGACY_BINARY', chars: 0 }); continue;
        }
        let text;
        if (['txt', 'csv', 'md'].includes(ext)) text = new TextDecoder().decode(buf);
        else {
          const f = await unzip(buf);
          if (ext === 'docx') text = docx(f);
          else if (ext === 'pptx') text = pptx(f);
          else { const sh = xlsx(f); window.ERG_SHEETS[file.id] = sh; text = sh.map(s => `### Sheet: ${s.name}${s.hidden ? ' (hidden)' : ''}\n${s.text}`).join('\n'); }
        }
        window.ERG_TEXT[file.id] = text;
        res.push({ id: file.id, name: file.name, status: text.trim() ? 'OK' : 'EMPTY', chars: text.length });
      } catch (e) { res.push({ id: file.id, name: file.name, status: 'ERROR ' + e.message, chars: 0 }); }
    }
    return res;
  };
  window.ERG_EXTRACT = function (id, max = 8000) {
    const sh = window.ERG_SHEETS[id];
    if (!sh) { const t = window.ERG_TEXT[id] || ''; return t.length > max ? t.slice(0, max) + `\n[...truncated, ${t.length - max} more chars]` : t; }
    const pri = s => /conclusion|executive|summary/i.test(s.name) ? 0 : /dashboard|update|project|cover|week/i.test(s.name) ? 1 : 2;
    const use = sh.filter(s => !s.hidden && !/\bref$/i.test(s.name.trim()) && s.text.trim()).sort((a, b) => pri(a) - pri(b));
    let out = '';
    for (const s of use) { const block = `### Sheet: ${s.name}\n${s.text}\n`; if (out.length + block.length > max) { out += block.slice(0, Math.max(0, max - out.length)) + `\n[...truncated; sheets not shown: ${use.slice(use.indexOf(s) + 1).map(x => x.name).join(', ') || 'none'}]`; break; } out += block; }
    return out || '(no visible content sheets)';
  };
  const kindOf = n => /\bref$/i.test(n.trim()) ? 'ref'
    : /conclusion|executive|summary/i.test(n) ? 'conclusion'
    : /p\s*&\s*l|p&l|profit|ebitda|income/i.test(n) ? 'pl'
    : /dashboard/i.test(n) ? 'dashboard'
    : /achiev|actual|target|kpi|performance/i.test(n) ? 'achievement'
    : /plan|strateg|tactic|action|project|initiative|root/i.test(n) ? 'plan'
    : /pipeline|account|prospect|lead|funnel|crm/i.test(n) ? 'pipeline'
    : /hiring|vacanc|recruit|headcount|manpower/i.test(n) ? 'hiring'
    : /event|conference|camp|course|program/i.test(n) ? 'events'
    : /raw|data|cases|list|log|export|transactions?/i.test(n) ? 'raw' : 'other';
  window.ERG_TABS = function (id) {
    const sh = window.ERG_SHEETS[id];
    if (!sh) { const t = window.ERG_TEXT[id] || ''; return [{ name: '(document)', hidden: false, rows: t.split('\n').length, chars: t.length, kind: 'other' }]; }
    return sh.map(s => ({ name: s.name, hidden: s.hidden, rows: s.grid.length, chars: s.text.length,
      kind: s.grid.length > 300 && kindOf(s.name) === 'other' ? 'raw' : kindOf(s.name) }));
  };
  window.ERG_SHEET = function (id, name, offset = 0, max = 12000) {
    const sh = window.ERG_SHEETS[id]; const t = sh ? (sh.find(s => s.name === name) || {}).text || '' : (window.ERG_TEXT[id] || '');
    let end = Math.min(t.length, offset + max); if (end < t.length) { const nl = t.lastIndexOf('\n', end); if (nl > offset) end = nl; }
    return { text: t.slice(offset, end), next: end < t.length ? end + 1 : null, total: t.length };
  };
  window.ERG_SUMMARY = function (id, name, opt = {}) {
    const s = (window.ERG_SHEETS[id] || []).find(x => x.name === name); if (!s) return { error: 'tab not found' };
    const g = s.grid; const num = v => { const x = String(v).replace(/[,\s]/g, '').replace(/^\((.*)\)$/, '-$1'); return /^-?\d+(\.\d+)?$/.test(x) ? +x : null; };
    let h = opt.headerRow ?? g.slice(0, 15).reduce((b, r, i) => { const k = Object.values(r).filter(v => num(v) === null).length; return k > b.k ? { i, k } : b; }, { i: 0, k: -1 }).i;
    const head = g[h] || {}; const cols = Object.keys(head); const data = g.slice(h + 1);
    // identifier / personal columns (phone, mobile, ID, code, number, name, national ID) are never summed or returned as values
    const idLike = h => /phone|mobile|tel\b|\bid\b|code|no\.?$|number|name|national|passport|patient|email/i.test(String(h));
    const numCols = cols.filter(c => !idLike(head[c]) && data.filter(r => r[c] != null).length && data.filter(r => num(r[c]) !== null).length / data.filter(r => r[c] != null).length > 0.8);
    const totals = {}; for (const c of numCols) totals[head[c]] = +data.reduce((a, r) => a + (num(r[c]) || 0), 0).toFixed(2);
    const groups = {}; let gc = opt.groupBy ? cols.find(c => String(head[c]).toLowerCase() === String(opt.groupBy).toLowerCase()) : null;
    if (gc && idLike(head[gc])) gc = null; // never group by a personal / identifier column
    if (gc) for (const r of data) { const k = r[gc] ?? '(blank)'; const e = groups[k] = groups[k] || { count: 0, sums: {} }; e.count++; for (const c of numCols) e.sums[head[c]] = +((e.sums[head[c]] || 0) + (num(r[c]) || 0)).toFixed(2); }
    return { tab: name, rows: data.length, columns: cols.map(c => head[c]).filter(h => !idLike(h)), numeric: numCols.map(c => head[c]), totals, groupBy: gc ? head[gc] : null, groups };
  };
  // Search large tabs instead of reading them end to end: returns matching rows (with tab name and the tab's header row)
  window.ERG_FIND = function (id, pattern, opt = {}) {
    const re = pattern instanceof RegExp ? pattern : new RegExp(pattern, 'i');
    const sh = window.ERG_SHEETS[id] || [{ name: '(document)', text: window.ERG_TEXT[id] || '' }];
    const out = []; const max = opt.max || 40, width = opt.width || 600;
    for (const s of sh) {
      if (opt.tabs && !opt.tabs.some(t => s.name.toLowerCase().includes(String(t).toLowerCase()))) continue;
      if (!opt.tabs && /\bref$/i.test(s.name.trim())) continue;
      const lines = s.text.split('\n'); const head = lines.find(l => (l.match(/\|/g) || []).length >= 4) || '';
      // phone numbers / long IDs are masked so personal data never reaches the notes
      for (const l of lines) if (re.test(l)) { out.push({ tab: s.name, header: head.slice(0, 300), row: l.slice(0, width).replace(/\+?\d[\d\s-]{8,}\d/g, '[number]') }); if (out.length >= max) return out; }
    }
    return out;
  };
})();
'ERG_READ / ERG_EXTRACT / ERG_TABS / ERG_SHEET / ERG_SUMMARY / ERG_FIND ready';
