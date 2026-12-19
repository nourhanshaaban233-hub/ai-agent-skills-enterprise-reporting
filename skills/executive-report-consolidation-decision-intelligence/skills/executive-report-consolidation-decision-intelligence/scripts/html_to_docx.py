"""html_to_docx.py - build the Word report from the report HTML (online mode; works anywhere with Python).

The HTML (made from references/report-template.html) is the single source: this script turns that SAME file into an
A4-portrait .docx with the same look, so the .html and the .docx always match.

    python html_to_docx.py "<report>.html"            -> writes "<report>.docx" next to it
    python html_to_docx.py "<report>.html" out.docx

Needs: python-docx (pip install python-docx). Optional: cairosvg (SVG diagrams -> PNG). Without cairosvg a diagram is
replaced by a small table of its labels, never by an empty gap.
Handles the template's elements: cover block, h1-h4, p, ul/ol, tables (header fill, numeric right-align), KPI tiles,
bar charts (table.bar / table.track with % widths), insight / note boxes, basis box, AI tags (span.ai-c/.ai-a/.ai-r),
status colours (.ok/.late/.miss/.diff), links, bold/italic, <br>, inline <svg>.
It prints a QA summary and exits with code 2 if the HTML still has template placeholders ({{...}}).
"""
import io
import re
import sys
from html.parser import HTMLParser

from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

NAVY, BLUE, GREY = "0B3D6B", "1F5A8A", "555555"
FILL = {"g": "2E8B57", "a": "E0A000", "r": "C0392B", "b": "2F6FB3", "t": "E8EEF5",
        "cv1": "2F6FB3", "cv2": "7FA7D6", "cv3": "C9D8EA"}
TAG = {"ai-c": ("24538A", "E4EDF6", "9FB3C8"), "ai-a": ("5B2D82", "EFE6F7", "BFA3D6"), "ai-r": ("8A5A10", "FFF1D6", "E3B56B")}
SPAN_COLOUR = {"ok": "1B6E2D", "late": "A35B00", "miss": "AA1111", "diff": "A5352B", "src": GREY}
VOID = {"br", "img", "meta", "hr", "col", "link", "input"}


class Node:
    def __init__(self, tag, attrs=None, parent=None):
        self.tag, self.attrs, self.parent, self.children = tag, dict(attrs or {}), parent, []

    @property
    def cls(self):
        return set((self.attrs.get("class") or "").split())

    def text(self):
        return "".join(c if isinstance(c, str) else c.text() for c in self.children)

    def find_all(self, tag):
        out = []
        for c in self.children:
            if isinstance(c, Node):
                if c.tag == tag:
                    out.append(c)
                out += c.find_all(tag)
        return out


class Builder(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = Node("root")
        self.cur = self.root
        self.raw_svg = []          # source text of each <svg>
        self._svg_depth, self._svg_buf = 0, None

    def handle_starttag(self, tag, attrs):
        if tag == "svg" or self._svg_depth:
            if tag == "svg":
                self._svg_depth += 1
                if self._svg_depth == 1:
                    self._svg_buf = []
            self._svg_buf.append(self.get_starttag_text())
            if tag == "svg" and self._svg_depth == 1:
                n = Node("svg", attrs, self.cur)
                self.cur.children.append(n)
                n.attrs["_i"] = str(len(self.raw_svg))
            elif tag == "text":
                pass
            return
        if tag in ("style", "script", "head", "title"):
            n = Node(tag, attrs, self.cur); self.cur.children.append(n); self.cur = n; return
        n = Node(tag, attrs, self.cur)
        self.cur.children.append(n)
        if tag not in VOID:
            self.cur = n

    def handle_startendtag(self, tag, attrs):
        if self._svg_depth:
            self._svg_buf.append(self.get_starttag_text()); return
        self.cur.children.append(Node(tag, attrs, self.cur))

    def handle_endtag(self, tag):
        if self._svg_depth:
            self._svg_buf.append(f"</{tag}>")
            if tag == "svg":
                self._svg_depth -= 1
                if self._svg_depth == 0:
                    self.raw_svg.append("".join(self._svg_buf))
            return
        n = self.cur
        while n is not self.root and n.tag != tag:
            n = n.parent
        if n is not self.root:
            self.cur = n.parent

    def handle_data(self, data):
        if self._svg_depth:
            self._svg_buf.append(data); return
        self.cur.children.append(data)


# ---------- low-level Word helpers ----------
def shade(el, hex_fill):
    pr = el._tc.get_or_add_tcPr() if hasattr(el, "_tc") else el._r.get_or_add_rPr()
    s = OxmlElement("w:shd"); s.set(qn("w:val"), "clear"); s.set(qn("w:color"), "auto"); s.set(qn("w:fill"), hex_fill)
    pr.append(s)


def run_border(run, hex_col):
    b = OxmlElement("w:bdr")
    for k, v in (("w:val", "single"), ("w:sz", "4"), ("w:space", "0"), ("w:color", hex_col)):
        b.set(qn(k), v)
    run._r.get_or_add_rPr().append(b)


def para_border_left(p, hex_col, fill):
    pPr = p._p.get_or_add_pPr()
    bdr = OxmlElement("w:pBdr"); left = OxmlElement("w:left")
    for k, v in (("w:val", "single"), ("w:sz", "24"), ("w:space", "6"), ("w:color", hex_col)):
        left.set(qn(k), v)
    bdr.append(left); pPr.append(bdr)
    s = OxmlElement("w:shd"); s.set(qn("w:val"), "clear"); s.set(qn("w:color"), "auto"); s.set(qn("w:fill"), fill)
    pPr.append(s)


def para_border_bottom(p, hex_col, sz="12"):
    pPr = p._p.get_or_add_pPr(); bdr = OxmlElement("w:pBdr"); b = OxmlElement("w:bottom")
    for k, v in (("w:val", "single"), ("w:sz", sz), ("w:space", "1"), ("w:color", hex_col)):
        b.set(qn(k), v)
    bdr.append(b); pPr.append(bdr)


def cell_margins(cell, cm=0.08):
    tcPr = cell._tc.get_or_add_tcPr(); mar = OxmlElement("w:tcMar")
    for side in ("top", "bottom", "left", "right"):
        e = OxmlElement(f"w:{side}"); e.set(qn("w:w"), str(int(cm * 567))); e.set(qn("w:type"), "dxa"); mar.append(e)
    tcPr.append(mar)


def table_borders(table, hex_col="B9C6D3", none=False):
    tblPr = table._tbl.tblPr; b = OxmlElement("w:tblBorders")
    for side in ("top", "left", "bottom", "right", "insideH", "insideV"):
        e = OxmlElement(f"w:{side}")
        e.set(qn("w:val"), "nil" if none else "single")
        if not none:
            e.set(qn("w:sz"), "4"); e.set(qn("w:color"), hex_col)
        b.append(e)
    tblPr.append(b)


def fixed_layout(table, widths):
    """Exact column widths (EMU) with a fixed table layout, so Word doesn't resize the bar segments."""
    tblPr = table._tbl.tblPr
    lay = OxmlElement("w:tblLayout"); lay.set(qn("w:type"), "fixed"); tblPr.append(lay)
    tw = OxmlElement("w:tblW"); tw.set(qn("w:w"), str(int(sum(widths) / 635))); tw.set(qn("w:type"), "dxa"); tblPr.append(tw)
    grid = table._tbl.tblGrid
    for gc, w in zip(grid.findall(qn("w:gridCol")), widths):
        gc.set(qn("w:w"), str(max(1, int(w / 635))))
    for row in table.rows:
        for cell, w in zip(row.cells, widths):
            cell.width = max(1, int(w))


def add_link(p, url, text):
    part = p.part
    r_id = part.relate_to(url, "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink", is_external=True)
    h = OxmlElement("w:hyperlink"); h.set(qn("r:id"), r_id)
    r = OxmlElement("w:r"); rPr = OxmlElement("w:rPr")
    c = OxmlElement("w:color"); c.set(qn("w:val"), "1F5A8A"); rPr.append(c)
    u = OxmlElement("w:u"); u.set(qn("w:val"), "single"); rPr.append(u)
    r.append(rPr); t = OxmlElement("w:t"); t.text = text; t.set(qn("xml:space"), "preserve"); r.append(t); h.append(r)
    p._p.append(h)


def clean(s):
    return re.sub(r"\s+", " ", s)


class Writer:
    def __init__(self, svgs):
        self.doc = Document(); self.svgs = svgs; self.stats = {"tables": 0, "charts": 0, "diagrams": 0, "diagram_fallbacks": 0, "ai_tags": 0}
        sec = self.doc.sections[0]
        sec.orientation = WD_ORIENT.PORTRAIT; sec.page_width, sec.page_height = Cm(21.0), Cm(29.7)
        for m in ("left_margin", "right_margin"):
            setattr(sec, m, Cm(1.8))
        sec.top_margin = sec.bottom_margin = Cm(1.7)
        self.text_width = Cm(21.0 - 3.6)
        st = self.doc.styles["Normal"]; st.font.name = "Arial"; st.font.size = Pt(10.5)
        st.element.rPr.rFonts.set(qn("w:eastAsia"), "Arial")
        st.paragraph_format.space_after = Pt(4); st.paragraph_format.line_spacing = 1.15

    # ---- inline content ----
    def inline(self, p, node, fmt=None):
        fmt = dict(fmt or {})
        for c in node.children:
            if isinstance(c, str):
                t = clean(c)
                if not t.strip() and (not p.runs or p.runs[-1].text.endswith(" ")):
                    continue
                self.run(p, t, fmt)
                continue
            tag, cls = c.tag, c.cls
            if tag in ("style", "script", "head", "title"):
                continue
            if tag == "br":
                p.add_run().add_break(); continue
            if tag == "svg":
                self.svg(c, p); continue
            if tag == "img":
                self.img(c, p); continue
            if tag == "a" and c.attrs.get("href", "").startswith("http"):
                add_link(p, c.attrs["href"], clean(c.text()).strip() or c.attrs["href"]); continue
            f = dict(fmt)
            if tag in ("b", "strong"):
                f["bold"] = True
            if tag in ("i", "em"):
                f["italic"] = True
            if tag == "span":
                tagcls = next((k for k in TAG if k in cls), None)
                if tagcls:
                    self.tag(p, clean(c.text()).strip(), tagcls); continue
                for k, col in SPAN_COLOUR.items():
                    if k in cls:
                        f["color"] = col; f["bold"] = k != "src"
            self.inline(p, c, f)

    def run(self, p, text, fmt):
        r = p.add_run(text)
        r.bold = fmt.get("bold"); r.italic = fmt.get("italic")
        if fmt.get("color"):
            r.font.color.rgb = RGBColor.from_string(fmt["color"])
        if fmt.get("size"):
            r.font.size = Pt(fmt["size"])
        return r

    def tag(self, p, text, k):
        fg, bg, bd = TAG[k]
        if p.runs and not p.runs[-1].text.endswith(" "):
            p.add_run(" ")
        r = p.add_run(" " + text + " "); r.bold = True; r.font.size = Pt(7)
        r.font.color.rgb = RGBColor.from_string(fg); shade(r, bg); run_border(r, bd)
        p.add_run(" ")
        self.stats["ai_tags"] += 1

    # ---- blocks ----
    def block(self, node, container=None):
        container = container or self.doc
        for c in node.children:
            if isinstance(c, str):
                if c.strip():
                    p = container.add_paragraph(); self.run(p, clean(c).strip(), {})
                continue
            self.element(c, container)

    def element(self, n, ct):
        tag, cls = n.tag, n.cls
        if tag in ("style", "script", "head", "title"):
            return
        if tag in ("html", "body", "section", "main", "article"):
            return self.block(n, ct)
        if tag == "div" and "cover" in cls:
            return self.cover(n, ct)
        if tag == "div" and "chart" in cls:
            return self.chart(n, ct)
        if tag == "div" and ({"insight", "note", "tip", "legend", "dlegend"} & cls):
            p = ct.add_paragraph()
            if {"legend", "dlegend"} & cls:
                self.inline(p, n, {"color": GREY, "size": 8.5, "italic": True})
            else:
                para_border_left(p, "3A8A3A" if "insight" in cls or "tip" in cls else "E0A000", "EEF5EC" if "insight" in cls or "tip" in cls else "FFF6E0")
                self.inline(p, n)
            return
        if tag == "div":
            if any(isinstance(c, Node) and c.tag in ("p", "table", "ul", "ol", "div", "h2", "h3", "h4", "svg") for c in n.children):
                return self.block(n, ct)
            p = ct.add_paragraph(); self.inline(p, n); return
        if tag in ("h1", "h2", "h3", "h4"):
            size, col = {"h1": (21, NAVY), "h2": (14, NAVY), "h3": (12, BLUE), "h4": (10.5, "333333")}[tag]
            p = ct.add_paragraph(); p.paragraph_format.space_before = Pt({"h1": 2, "h2": 16, "h3": 10, "h4": 6}[tag])
            p.paragraph_format.keep_with_next = True
            self.inline(p, n, {"bold": True, "color": col, "size": size})
            if tag == "h2":
                para_border_bottom(p, NAVY)
            return
        if tag == "p":
            p = ct.add_paragraph()
            self.inline(p, n, {"color": GREY, "size": 9} if "src" in cls else {"size": 9.5} if "about" in cls else {})
            return
        if tag in ("ul", "ol"):
            for i, li in enumerate([c for c in n.children if isinstance(c, Node) and c.tag == "li"], 1):
                p = ct.add_paragraph(style="List Number" if tag == "ol" else "List Bullet")
                self.inline(p, li)
            return
        if tag == "table":
            return self.table(n, ct)
        if tag == "svg":
            p = ct.add_paragraph(); return self.svg(n, p, ct)
        if tag == "img":
            p = ct.add_paragraph(); return self.img(n, p)
        if tag == "hr":
            p = ct.add_paragraph(); para_border_bottom(p, "B9C6D3", "6"); return
        p = ct.add_paragraph(); self.inline(p, n)

    def cover(self, n, ct):
        for c in n.children:
            if not isinstance(c, Node):
                continue
            if "org" in c.cls:
                p = ct.add_paragraph(); self.inline(p, c, {"bold": True, "color": NAVY, "size": 9})
            elif "sub" in c.cls:
                p = ct.add_paragraph(); self.inline(p, c, {"color": BLUE, "size": 12})
            elif c.tag == "table":
                rows = c.find_all("tr")
                t = ct.add_table(rows=len(rows), cols=2); table_borders(t, none=True); t.autofit = False
                for i, tr in enumerate(rows):
                    tds = [x for x in tr.children if isinstance(x, Node) and x.tag in ("td", "th")]
                    for j in range(min(2, len(tds))):
                        cell = t.rows[i].cells[j]; cell.width = Cm(4.2) if j == 0 else self.text_width - Cm(4.2)
                        p = cell.paragraphs[0]; p.paragraph_format.space_after = Pt(0)
                        self.inline(p, tds[j], {"color": GREY, "size": 9.5} if j == 0 else {"size": 9.5})
            else:
                self.element(c, ct)
        p = ct.add_paragraph(); para_border_bottom(p, NAVY, "18")

    def table(self, n, ct):
        cls = n.cls
        if "tiles" in cls:
            return self.tiles(n, ct)
        if "bar" in cls or n.attrs.get("title") == "bar":
            return self.bars(n, ct)
        rows = [r for r in n.find_all("tr") if self._own(r, n)]
        if not rows:
            return
        ncol = max(sum(int(c.attrs.get("colspan", 1)) for c in r.children if isinstance(c, Node) and c.tag in ("td", "th")) for r in rows)
        t = ct.add_table(rows=len(rows), cols=ncol); table_borders(t); t.alignment = WD_TABLE_ALIGNMENT.LEFT
        basis = "basis" in cls
        for i, tr in enumerate(rows):
            j = 0
            for td in [c for c in tr.children if isinstance(c, Node) and c.tag in ("td", "th")]:
                if j >= ncol:
                    break
                span = int(td.attrs.get("colspan", 1)); cell = t.cell(i, j)
                if span > 1:
                    cell = cell.merge(t.cell(i, min(ncol - 1, j + span - 1)))
                cell_margins(cell); p = cell.paragraphs[0]; p.paragraph_format.space_after = Pt(0)
                head = td.tag == "th"
                total, recon, group = bool({"total", "subtotal"} & tr.cls), "recon" in tr.cls, "group" in tr.cls
                f = {"size": 9, "bold": head or (basis and j == 0) or total or group}
                if recon:
                    f.update({"italic": True, "color": "A5352B"})
                if group:
                    f.update({"color": NAVY})
                fnf = {"fav": ("DFF0E3", "1B6E2D"), "unf": ("FBE3E0", "AA1111"), "att": ("FFF1D6", "8A5A10")}
                hit = next((fnf[k] for k in td.cls if k in fnf), None) if head else None
                if hit:
                    shade(cell, hit[0]); f["color"] = hit[1]
                elif head:
                    shade(cell, "E4EDF6")
                elif group:
                    shade(cell, "EEF3F8")
                elif (basis and j == 0) or "total" in tr.cls:
                    shade(cell, "F3F6F9")
                elif recon:
                    shade(cell, "FDF3F1")
                if "n" in td.cls:
                    p.alignment = WD_ALIGN_PARAGRAPH.RIGHT
                nested = [c for c in td.children if isinstance(c, Node) and c.tag in ("table", "ul", "ol", "p", "div")]
                if nested:
                    first = True
                    for c in td.children:
                        if isinstance(c, Node) and c.tag in ("table", "ul", "ol", "p", "div"):
                            self.element(c, cell)
                        elif (isinstance(c, str) and c.strip()) or isinstance(c, Node):
                            q = p if first else cell.add_paragraph(); first = False
                            self.inline(q, _wrap(c), f)
                else:
                    self.inline(p, td, f)
                j += span
            if i == 0 and any(isinstance(c, Node) and c.tag == "th" for c in tr.children):
                trPr = t.rows[0]._tr.get_or_add_trPr(); h = OxmlElement("w:tblHeader"); h.set(qn("w:val"), "true"); trPr.append(h)
        if basis and ncol == 2:
            fixed_layout(t, [Cm(4.0), self.text_width - Cm(4.0)])
        self.stats["tables"] += 1
        ct.add_paragraph().paragraph_format.space_after = Pt(2)

    @staticmethod
    def _own(tr, table):
        p = tr.parent
        while p is not None and p.tag != "table":
            p = p.parent
        return p is table

    def tiles(self, n, ct):
        tds = [td for td in n.find_all("td")]
        if not tds:
            return
        t = ct.add_table(rows=1, cols=len(tds)); table_borders(t, "B9C6D3")
        for j, td in enumerate(tds):
            cell = t.cell(0, j); shade(cell, "F3F6F9"); cell_margins(cell, 0.15)
            big = next((d for d in td.children if isinstance(d, Node) and "big" in d.cls), None)
            lab = next((d for d in td.children if isinstance(d, Node) and "lab" in d.cls), None)
            p = cell.paragraphs[0]; p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.paragraph_format.space_after = Pt(0)
            self.inline(p, big or td, {"bold": True, "color": NAVY, "size": 16})
            if lab:
                q = cell.add_paragraph(); q.alignment = WD_ALIGN_PARAGRAPH.CENTER; self.inline(q, lab, {"color": GREY, "size": 8.5})
        self.stats["charts"] += 1
        ct.add_paragraph().paragraph_format.space_after = Pt(2)

    def chart(self, n, ct):
        for c in n.children:
            if not isinstance(c, Node):
                continue
            if "ct" in c.cls:
                p = ct.add_paragraph(); p.paragraph_format.keep_with_next = True; self.inline(p, c, {"bold": True, "color": NAVY, "size": 10})
            elif c.tag == "table":
                self.bars(c, ct)
            elif "src" in c.cls:
                p = ct.add_paragraph(); self.inline(p, c, {"color": GREY, "size": 8.5})
            else:
                self.element(c, ct)

    def bars(self, n, ct):
        """table.bar rows: label | track (nested table.track with td widths in %) | value. A lone table.track = strip."""
        if "track" in n.cls:
            rows = [("", n, "")]
        else:
            rows = []
            for tr in [r for r in n.find_all("tr") if self._own(r, n)]:
                tds = [c for c in tr.children if isinstance(c, Node) and c.tag == "td"]
                trk = next((td.find_all("table")[0] for td in tds if td.find_all("table")), None)
                lbl = clean(tds[0].text()).strip() if tds else ""
                val = clean(tds[-1].text()).strip() if len(tds) > 2 else ""
                rows.append((lbl, trk, val))
        has_lbl = any(r[0] for r in rows)
        val_len = max((len(r[2]) for r in rows), default=0)
        label_w, val_w = (Cm(4.2), Cm(min(5.0, max(1.6, 0.19 * val_len + 0.4)))) if has_lbl else (0, 0)
        track_w = self.text_width - label_w - val_w
        for lbl, trk, val in rows:
            segs = []
            if trk is not None:
                for td in trk.find_all("td"):
                    colour = next((FILL[k] for k in td.cls if k in FILL), "E8EEF5")
                    segs.append([pct(td), colour, clean(td.text()).strip()])
            segs = [s for s in segs if s[0] > 0] or [[100.0, "E8EEF5", ""]]
            tot = sum(s[0] for s in segs)
            if tot < 100:
                segs.append([100.0 - tot, "E8EEF5", ""])
            widths = ([label_w] if has_lbl else []) + [int(track_w * s[0] / max(tot, 100.0)) for s in segs] + ([val_w] if has_lbl else [])
            t = ct.add_table(rows=1, cols=len(widths)); table_borders(t, none=True); fixed_layout(t, widths)
            row = t.rows[0]; row.height = Cm(0.42)
            k = 0
            if has_lbl:
                c = row.cells[0]; cell_margins(c, 0.05); p = c.paragraphs[0]; p.paragraph_format.space_after = Pt(0)
                self.run(p, lbl, {"size": 8.5}); k = 1
            for s in segs:
                c = row.cells[k]; shade(c, s[1]); cell_margins(c, 0.03); p = c.paragraphs[0]; p.paragraph_format.space_after = Pt(0)
                # label inside a segment only when it is wide enough to read (e.g. "10 on time")
                if s[2] and s[0] >= 12:
                    self.run(p, s[2], {"size": 7, "bold": True, "color": "FFFFFF" if s[1] not in ("E8EEF5", "C9D8EA") else "333333"})
                k += 1
            if has_lbl:
                c = row.cells[k]; cell_margins(c, 0.05); p = c.paragraphs[0]; p.alignment = WD_ALIGN_PARAGRAPH.RIGHT
                p.paragraph_format.space_after = Pt(0); self.run(p, val, {"size": 8.5, "bold": True})
            gap = ct.add_paragraph(); gap.paragraph_format.space_after = Pt(0); gap.paragraph_format.line_spacing = Pt(3)
            for r_ in gap.runs:
                r_.font.size = Pt(2)
        self.stats["charts"] += 1

    def img(self, n, p):
        """Embed the original image bytes (no recompression), scaled to fit the text width."""
        import base64
        import os
        src = n.attrs.get("src", "")
        try:
            if src.startswith("data:"):
                data = io.BytesIO(base64.b64decode(src.split(",", 1)[1]))
            else:
                path = src if os.path.isabs(src) else os.path.join(self.base_dir, src.replace("/", os.sep))
                data = open(path, "rb")
            p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            pic = p.add_run().add_picture(data)
            if pic.width > self.text_width:
                ratio = self.text_width / pic.width
                pic.width, pic.height = int(pic.width * ratio), int(pic.height * ratio)
            self.stats["images"] = self.stats.get("images", 0) + 1
        except Exception as e:  # missing file: say so instead of a silent gap
            self.run(p, f"[image not found: {src[:60]}]", {"color": "A5352B", "size": 8})

    def svg(self, n, p, ct=None):
        src = self.svgs[int(n.attrs["_i"])]
        try:
            import cairosvg
            png = cairosvg.svg2png(bytestring=src.encode("utf-8"), scale=2.0)
            w = float(re.sub(r"[^\d.]", "", n.attrs.get("width", "900")) or 900)
            width = min(self.text_width, Cm(w / 96 * 2.54))
            p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            p.add_run().add_picture(io.BytesIO(png), width=width)
            self.stats["diagrams"] += 1
        except Exception:
            labels = [clean(x) for x in re.findall(r"<text[^>]*>(.*?)</text>", src, flags=re.S)]
            labels = [re.sub(r"<[^>]+>", "", x).strip() for x in labels if x.strip()]
            title = labels[0] if labels else "Diagram"
            self.run(p, title, {"bold": True, "color": NAVY, "size": 10})
            rest = labels[1:]
            if rest:
                cols = 3; rows = (len(rest) + cols - 1) // cols
                t = (ct or self.doc).add_table(rows=rows, cols=cols)
                table_borders(t)
                for k, lab in enumerate(rest):
                    c = t.cell(k // cols, k % cols); q = c.paragraphs[0]; q.paragraph_format.space_after = Pt(0); self.run(q, lab, {"size": 8.5})
            self.stats["diagram_fallbacks"] += 1


def pct(td):
    """Width of a bar segment in % from width="27%" or style="width:27%"."""
    m = re.search(r"([\d.]+)", td.attrs.get("width") or "") or re.search(r"width\s*:\s*([\d.]+)%", td.attrs.get("style") or "")
    try:
        return max(0.0, min(100.0, float(m.group(1)))) if m else 0.0
    except ValueError:
        return 0.0


def _wrap(c):
    w = Node("span", {}, None); w.children = [c]; return w


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    src = sys.argv[1]; out = sys.argv[2] if len(sys.argv) > 2 else re.sub(r"\.html?$", "", src, flags=re.I) + ".docx"
    html = open(src, encoding="utf-8").read()
    left = re.findall(r"\{\{[^}]*\}\}", html)
    b = Builder(); b.feed(html)
    w = Writer(b.raw_svg); w.base_dir = __import__("os").path.dirname(__import__("os").path.abspath(src)); w.block(b.root)
    title = re.search(r"<title>(.*?)</title>", html, re.S)
    if title:
        w.doc.core_properties.title = clean(title.group(1)).strip()
    w.doc.core_properties.author = "Executive Report Consolidation & Decision Intelligence"
    w.doc.save(out)
    s = w.stats
    print(f"Saved: {out}")
    print(f"A4 portrait | tables {s['tables']} | charts {s['charts']} | diagrams {s['diagrams']} (fallback {s['diagram_fallbacks']}) | AI tags {s['ai_tags']}")
    if left:
        print(f"QA FAIL: {len(left)} template placeholder(s) left, e.g. {left[:3]}")
        sys.exit(2)
    print("QA OK: no template placeholders left")


if __name__ == "__main__":
    main()
