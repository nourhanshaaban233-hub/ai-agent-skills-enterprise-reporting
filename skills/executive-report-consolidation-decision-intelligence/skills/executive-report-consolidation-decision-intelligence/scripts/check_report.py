"""Quality gate for a generated executive report (HTML), run BEFORE building the Word file.

Usage:  python check_report.py "<report>.html"
Exit 0 = pass (warnings may be printed), 2 = at least one FAIL. Fix the HTML and run again until it passes.

FAIL checks
  F1 template placeholders left ({{ … }})
  F2 section numbers not continuous (1, 2, 3 … after optional sections were removed)
  F3 cross-footing: in every <table class="sum">, each <tr class="total"> must equal the sum of the rows above it
     (back to the previous total; <tr class="recon"> reconciliation rows count as parts). Tolerance 0.5% / 0.5.
  F4 every Reporting basis box (table.basis) states "as of"
  F5 every Reporting basis box has an "About this report" line (p.about) in its child section
  F6 decisions table (section "Decisions") has Priority and Level columns
  F7 a mix bar (K4, class cv1) or a diagnostic label is used but there is no legend (.dlegend)
  F8 reconciliation rows exist but section 8 has no "Reconciliation" table
  F9 a child section has no "Tabs read" table (table.tabs) in Appendix B
  F10 section 1 has neither a Performance at a glance table (table.fnf) nor a "Not applicable: …" line (p.na)
  F11 "Where the value is lost" has neither an insight table (table.insight5) with Observation / Variance / Root cause /
      Financial impact / Implication, nor a "Not applicable: …" line (p.na)
  F12 an insight row with an empty Root cause or Financial impact cell
  F13 the AI-content counts on the cover / Appendix C totals differ from the tags actually used in the report
  F14 personal data (phone numbers, long IDs) found in the report
WARN checks
  W1 a figure in the executive summary / key messages that does not appear anywhere else in the report
     (tables, tiles, notes). Either it is wrong, or it is AI-computed and must be tagged and listed in Appendix C.
  W2 the title says a week (W1–W5) but the cover period says a whole month, or the reverse
  W3 owner / due date cells that say "Not stated" (look them up in the plan first, Step 3c)
  W4 a strict-mode report that still contains "How the numbers connect"
"""
import re
import sys
from html.parser import HTMLParser

VOID = {"br", "img", "hr", "meta", "link", "input", "col", "area", "base", "source", "wbr"}


class N:
    def __init__(self, tag, attrs, parent):
        self.tag, self.attrs, self.parent, self.kids = tag, dict(attrs), parent, []

    def cls(self):
        return set((self.attrs.get("class") or "").split())

    def text(self):
        out = []
        for k in self.kids:
            out.append(k if isinstance(k, str) else k.text())
        return "".join(out)

    def find(self, pred):
        res = []
        for k in self.kids:
            if isinstance(k, N):
                if pred(k):
                    res.append(k)
                res.extend(k.find(pred))
        return res


class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = N("root", {}, None)
        self.cur = self.root

    def handle_starttag(self, tag, attrs):
        n = N(tag, attrs, self.cur)
        self.cur.kids.append(n)
        if tag not in VOID:
            self.cur = n

    def handle_endtag(self, tag):
        c = self.cur
        while c is not None and c.tag != tag:
            c = c.parent
        if c is not None and c.parent is not None:
            self.cur = c.parent

    def handle_data(self, d):
        self.cur.kids.append(d)


NUM = re.compile(r"(?<![\w.])[-−]?\d[\d,]*(?:\.\d+)?\s*(?:[KMB]\b|bn\b|%)?", re.I)


def value(s):
    """Parse '10,331,120', 'EGP 14.05M', '525K', '(1,200)' -> float; None if not a single number. Percent -> None."""
    s = s.strip().replace("−", "-")
    if not s or "%" in s:
        return None
    neg = s.startswith("(") and s.endswith(")")
    m = re.findall(r"-?\d[\d,]*(?:\.\d+)?\s*(?:[KMB]\b|bn\b)?", s, re.I)
    if len(m) != 1:
        return None
    t = m[0].replace(",", "").strip()
    mult = 1
    if t[-2:].lower() == "bn":
        mult, t = 1e9, t[:-2]
    elif t[-1:].upper() in "KMB" and not t[-1:].isdigit():
        mult = {"K": 1e3, "M": 1e6, "B": 1e9}[t[-1].upper()]
        t = t[:-1]
    try:
        v = float(t.strip()) * mult
    except ValueError:
        return None
    return -v if neg else v


def numbers_in(text):
    out = []
    for m in NUM.finditer(text):
        raw = m.group(0).strip()
        digits = re.sub(r"\D", "", raw.split(".")[0])
        if len(digits) < 2 and not re.search(r"[KMB%]|bn", raw, re.I):
            continue  # skip list numbers, single digits
        if re.fullmatch(r"20\d\d", raw):
            continue  # years
        pct = raw.endswith("%")
        v = float(re.sub(r"[^\d.\-]", "", raw.replace(",", "")) or 0) if pct else value(raw)
        if v is not None:
            out.append((raw, v, pct))
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    html = open(sys.argv[1], encoding="utf-8").read()
    p = P(); p.feed(html); root = p.root
    fails, warns = [], []

    # F1
    left = re.findall(r"\{\{[^}]*\}\}", html)
    if left:
        fails.append(f"F1 {len(left)} template placeholder(s) left, e.g. {left[:2]}")

    # F2 section numbering
    h2s = [re.sub(r"\s+", " ", h.text()).strip() for h in root.find(lambda n: n.tag == "h2")]
    nums = [int(m.group(1)) for t in h2s for m in [re.match(r"(\d+)\.", t)] if m]
    if nums and nums != list(range(1, len(nums) + 1)):
        fails.append(f"F2 section numbers are {nums}; renumber them 1..{len(nums)} (and update references to them)")

    # F3 cross-footing
    for ti, t in enumerate(root.find(lambda n: n.tag == "table" and "sum" in n.cls()), 1):
        rows = t.find(lambda n: n.tag == "tr")
        head = [c for c in rows[0].kids if isinstance(c, N) and c.tag in ("th", "td")] if rows else []
        names = [re.sub(r"\s+", " ", c.text()).strip() for c in head]
        acc = None
        for r in rows[1:]:
            cells = [c for c in r.kids if isinstance(c, N) and c.tag in ("th", "td")]
            vals = [value(c.text()) for c in cells]
            if "total" in r.cls():
                if acc:
                    label = re.sub(r"\s+", " ", cells[0].text()).strip() if cells else "Total"
                    for i, v in enumerate(vals):
                        if i == 0 or v is None or i >= len(acc) or acc[i] is None or "%" in (names[i] if i < len(names) else ""):
                            continue
                        if abs(acc[i] - v) > max(0.5, abs(v) * 0.005):
                            col = names[i] if i < len(names) else f"col {i+1}"
                            fails.append(f"F3 table {ti} '{label}' / {col}: parts add up to {acc[i]:,.0f} but total says {v:,.0f} "
                                         f"(gap {acc[i]-v:,.0f}); add a reconciliation row or correct the figure")
                acc = None
                continue
            if "subtotal" in r.cls():
                continue
            if acc is None:
                acc = [None] * len(vals)
            acc += [None] * (len(vals) - len(acc))
            for i, v in enumerate(vals):
                if v is not None:
                    acc[i] = (acc[i] or 0) + v

    # F4 / F5 basis boxes and About lines
    basis = root.find(lambda n: n.tag == "table" and "basis" in n.cls())
    for b in basis:
        if not re.search(r"\bas of\b", b.text(), re.I):
            fails.append("F4 a Reporting basis box has no 'as of' date: " + re.sub(r"\s+", " ", b.text())[:90])
    about = root.find(lambda n: n.tag == "p" and "about" in n.cls())
    if len(about) < len(basis):
        fails.append(f"F5 {len(basis)} child sections but only {len(about)} 'About this report' lines (p.about)")

    # F6 decisions table columns
    body = html
    dsec = re.search(r"<h2[^>]*>\s*\d*\.?\s*Decisions.*?(?=<h2)", body, re.S | re.I)
    if dsec:
        hdr = re.findall(r"<th[^>]*>(.*?)</th>", dsec.group(0), re.S | re.I)
        hdr = [re.sub(r"<[^>]+>", "", h).strip().lower() for h in hdr]
        for need in ("priority", "level"):
            if not any(h.startswith(need) for h in hdr):
                fails.append(f"F6 decisions table has no '{need.title()}' column")
    else:
        fails.append("F6 no 'Decisions for leadership' section found")

    # F7 legend for diagnostic mix
    uses_mix = bool(root.find(lambda n: "cv1" in n.cls())) or re.search(r"\b(throughput|SLA)\b", re.sub(r"<[^>]+>", " ", body), re.I)
    if uses_mix and not root.find(lambda n: "dlegend" in n.cls()):
        fails.append("F7 conversion / throughput / SLA labels are used without a legend (.dlegend)")

    # F8 reconciliation rows need the section 8 table
    if root.find(lambda n: n.tag == "tr" and "recon" in n.cls()) and not re.search(r"<h3[^>]*>[^<]*Reconciliation", body, re.I):
        fails.append("F8 reconciliation rows are used but section 8 has no 'Reconciliation' table")

    # F9 Appendix B lists the tabs read for every child
    tabs = root.find(lambda n: n.tag == "table" and "tabs" in n.cls())
    if basis and len(tabs) < len(basis):
        fails.append(f"F9 {len(basis)} child sections but only {len(tabs)} 'Tabs read' tables (table.tabs) in Appendix B")

    no_data = re.search(r"No child submissions for", body, re.I)
    strict = re.search(r"Mode:\s*Strict", body, re.I)
    def section(title_re):
        m = re.search(r"<h2[^>]*>\s*\d*\.?\s*" + title_re + r".*?(?=<h2|\Z)", body, re.S | re.I)
        return m.group(0) if m else ""
    na = lambda sec: re.search(r'class="na"[^>]*>\s*(<b>)?\s*Not applicable', sec, re.I)
    # F10 favourable / non-favourable block (or an explicit, honest "Not applicable")
    if not no_data and not root.find(lambda n: n.tag == "table" and "fnf" in n.cls()) and not na(section(r"Executive summary")):
        fails.append("F10 section 1 has neither a 'Performance at a glance' table (table.fnf) nor a 'Not applicable: …' line (p.na)")
    # F11 / F12 insight table in 'Where the value is lost'
    wsec = section(r"Where the value is lost")
    if wsec:
        ins = root.find(lambda n: n.tag == "table" and "insight5" in n.cls())
        if not ins and not na(wsec):
            fails.append("F11 'Where the value is lost' has neither an insight table (table.insight5) nor a 'Not applicable: …' line (p.na)")
        for t in ins:
            rows = t.find(lambda n: n.tag == "tr")
            hdr = [re.sub(r"\s+", " ", c.text()).strip().lower() for c in rows[0].kids if isinstance(c, N) and c.tag == "th"] if rows else []
            need = ["observation", "variance", "root cause", "impact", "implication"]
            miss = [x for x in need if not any(x in h for h in hdr)]
            if miss:
                fails.append(f"F11 insight table is missing column(s): {', '.join(miss)}")
                continue
            rc = next(i for i, h in enumerate(hdr) if "root cause" in h); im = next(i for i, h in enumerate(hdr) if "impact" in h)
            for r in rows[1:]:
                if "group" in r.cls():
                    continue
                cells = [c for c in r.kids if isinstance(c, N) and c.tag in ("td", "th")]
                for i, what in ((rc, "Root cause (use the file's cause, an evidenced AI analysis, or 'Needs investigation')"),
                                (im, "Financial impact (an amount with its basis, or 'not quantifiable from the files')")):
                    if i < len(cells) and not cells[i].text().strip():
                        fails.append(f"F12 empty {what}: '{re.sub(chr(10), ' ', cells[0].text()).strip()[:60]}'")
    # F13 AI-content counts on the cover and in Appendix C must equal the tags actually used in the report
    cover = re.search(r'<div class="cover">.*?</div>\s*(?=<h2)', body, re.S)
    appc = re.search(r"<h2[^>]*>\s*Appendix C.*", body, re.S | re.I)
    rest_html = body
    if cover: rest_html = rest_html.replace(cover.group(0), "")
    if appc: rest_html = rest_html.replace(appc.group(0), "")
    used = {k: len(re.findall(r'class="%s"' % k, rest_html)) for k in ("ai-c", "ai-a", "ai-r")}
    def stated(text):
        t = re.sub(r"<span class=\"(ai-[car])\">[^<]*</span>", r" \1 ", text or "")
        return {k: int(m.group(1)) for k in ("ai-c", "ai-a", "ai-r") for m in [re.search(r"(\d+)\s*" + k, t)] if m}
    if cover:
        s = stated(cover.group(0))
        bad = [f"{k}: cover {s.get(k)} vs {used[k]} in report" for k in used if k in s and s[k] != used[k]]
        if bad:
            fails.append("F13 AI-content counts on the cover don't match the tags in the report (" + "; ".join(bad) + "); count the tags and correct the cover and Appendix C")
    if appc:
        tl = re.search(r"Totals:\s*(\d+)\s*AI-computed\s*·\s*(\d+)\s*AI analysis\s*·\s*(\d+)\s*AI-recommended", re.sub(r"<[^>]+>", "", appc.group(0)))
        if tl and [int(x) for x in tl.groups()] != [used["ai-c"], used["ai-a"], used["ai-r"]]:
            fails.append(f"F13 Appendix C totals {list(map(int, tl.groups()))} don't match the tags in the report {[used['ai-c'], used['ai-a'], used['ai-r']]}")
    # F14 personal data: phone numbers / long IDs must never appear
    plain = re.sub(r"<[^>]+>", " ", body)
    pd = re.findall(r"(?<![\d,.])(?:\+?9665\d{8}|\+?20\d{10}|0\d{9,10}|\d{12,})(?![\d,.])", plain)
    if pd:
        fails.append(f"F14 {len(pd)} phone-number or ID-like value(s) found (e.g. {pd[0][:4]}…); remove personal data — aggregates only")

    # W4 strict mode must not carry inferred links
    if strict and re.search(r"How the numbers connect", body, re.I):
        warns.append("W4 strict mode report still has 'How the numbers connect'; remove it (strict keeps figures and file-stated causes only)")

    # W3 owner / due still "Not stated" in action, project and decision tables
    ns = 0
    for t in root.find(lambda n: n.tag == "table"):
        rows = t.find(lambda n: n.tag == "tr")
        if not rows:
            continue
        hdr = [re.sub(r"\s+", " ", c.text()).strip().lower() for c in rows[0].kids if isinstance(c, N) and c.tag in ("th", "td")]
        idx = [i for i, h in enumerate(hdr) if h.startswith("owner") or h.startswith("due")]
        for r in rows[1:]:
            cells = [c for c in r.kids if isinstance(c, N) and c.tag in ("th", "td")]
            ns += sum(1 for i in idx if i < len(cells) and re.search(r"not stated", cells[i].text(), re.I))
    if ns:
        warns.append(f"W3 {ns} owner / due cells say 'Not stated': search the plan and other tabs first (Step 3c); "
                     "keep only those no file gives and list them under 'Still not stated' in Appendix B")

    # W1 summary figures must exist elsewhere
    m = re.search(r"(<h2[^>]*>\s*1\.\s*Executive summary.*?)(?=<h3[^>]*>\s*1\.3)", body, re.S | re.I)
    if m:
        summary = re.sub(r"<[^>]+>", " ", m.group(1))
        rest = re.sub(r"<[^>]+>", " ", body.replace(m.group(1), ""))
        pool = numbers_in(rest)
        for raw, v, pct in numbers_in(summary):
            ok = any(pp == pct and (abs(vv - v) <= max(0.051 if pct else 0.5, abs(v) * 0.005)) for _, vv, pp in pool)
            if not ok:
                warns.append(f"W1 summary figure '{raw}' is not found in any table or note; check it, or tag it AI-computed and list it in Appendix C")

    # W2 title vs period
    title = re.search(r"<title>(.*?)</title>", body, re.S | re.I)
    period = re.search(r"Reporting period</td>\s*<td>(.*?)</td>", body, re.S | re.I)
    if title and period:
        strip_ranges = lambda s: re.sub(r"(W|Week\s*)[1-5]\s*[–-]\s*(W|Week\s*)?[1-5]|weeks?\s*[1-5]\s*[–-]\s*[1-5]", "", re.sub(r"<[^>]+>", "", s), flags=re.I)
        tw = re.search(r"\bW([1-5])\b|Week\s*([1-5])", strip_ranges(title.group(1)), re.I)
        pw = re.search(r"\bW([1-5])\b|Week\s*([1-5])", strip_ranges(period.group(1)).split("(")[0], re.I)
        if bool(tw) != bool(pw):
            warns.append(f"W2 title '{title.group(1).strip()}' and period '{re.sub('<[^>]+>', '', period.group(1)).strip()}' disagree on week vs whole month")

    for f in fails:
        print("FAIL", f)
    for w in warns:
        print("WARN", w)
    print(f"Report check: {len(fails)} fail, {len(warns)} warning(s)")
    sys.exit(2 if fails else 0)


if __name__ == "__main__":
    main()
