#!/usr/bin/env python3
"""
Generate the SlideFun security audit report as a PDF.

Pure-stdlib PDF writer (no reportlab/pandoc available in this environment).
Supports: headings, body text, bullets, severity badges, tables, code blocks,
page numbers, and a wrapped monospace style.

Usage: python3 tools/audit/gen_audit_pdf.py [output.pdf]
"""

import sys
import zlib
from pathlib import Path

# ---------------------------------------------------------------- page geometry
PW, PH = 595.28, 841.89          # A4 points
ML, MR = 56.0, 56.0
MT, MB = 64.0, 58.0
CW = PW - ML - MR                # content width

F_REG, F_BOLD, F_MONO, F_OBL = "F1", "F2", "F3", "F4"
WF = {                           # avg glyph width factor per font
    F_REG: 0.497, F_BOLD: 0.535, F_MONO: 0.600, F_OBL: 0.497,
}

INK = (0.10, 0.11, 0.13)
MUTED = (0.42, 0.45, 0.50)
RULE = (0.85, 0.87, 0.89)
ACCENT = (0.09, 0.36, 0.72)
SEV = {
    "CRITICAL": (0.74, 0.11, 0.11),
    "HIGH": (0.85, 0.33, 0.05),
    "MEDIUM": (0.72, 0.53, 0.04),
    "LOW": (0.20, 0.40, 0.62),
    "INFO": (0.36, 0.40, 0.45),
    "NOTE": (0.36, 0.40, 0.45),
}


def esc(s: str) -> str:
    out = []
    for ch in s:
        if ch in "()\\":
            out.append("\\" + ch)
        elif ord(ch) < 32:
            out.append(" ")
        elif ord(ch) < 127:
            out.append(ch)
        else:
            # WinAnsi-ish fallbacks so we never emit raw multibyte
            out.append({
                "→": "->", "←": "<-", "≤": "<=", "≥": ">=",
                "≈": "~=", "≠": "!=", "—": "-", "–": "-",
                "‘": "'", "’": "'", "“": '"', "”": '"',
                "•": "-", "×": "x", "·": ".", "…": "...",
                "đ": "d", "✓": "v", "✗": "x",
            }.get(ch, "?"))
    return "".join(out)


def twidth(text: str, size: float, font: str) -> float:
    return len(text) * size * WF[font]


def wrap(text: str, size: float, font: str, width: float):
    words, lines, cur = text.split(), [], ""
    for w in words:
        trial = w if not cur else cur + " " + w
        if twidth(trial, size, font) <= width or not cur:
            cur = trial
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines or [""]


class PDF:
    def __init__(self):
        self.pages = []
        self.buf = []
        self.y = PH - MT
        self.page_no = 0
        self._new_page()

    # ------------------------------------------------------------- page plumbing
    def _new_page(self):
        if self.buf:
            self.pages.append("\n".join(self.buf))
        self.buf = []
        self.page_no += 1
        self.y = PH - MT
        if self.page_no > 1:
            self._runhead()

    def _runhead(self):
        self.buf.append("q 0.55 0.58 0.62 rg BT /%s 7.5 Tf 1 0 0 1 %.2f %.2f Tm (%s) Tj ET Q"
                        % (F_REG, ML, PH - 42, esc("SlideFun Protocol - Security Audit")))
        self.buf.append("q %.3f %.3f %.3f RG 0.5 w %.2f %.2f m %.2f %.2f l S Q"
                        % (*RULE, ML, PH - 50, PW - MR, PH - 50))

    def need(self, h: float):
        if self.y - h < MB:
            self._new_page()

    def finish(self, path: Path, title: str):
        if self.buf:
            self.pages.append("\n".join(self.buf))
        self._footers()
        self._write(path, title)

    def _footers(self):
        total = len(self.pages)
        for i in range(total):
            if i == 0:
                continue
            lbl = "Page %d of %d" % (i + 1, total)
            w = twidth(lbl, 7.5, F_REG)
            self.pages[i] += (
                "\nq %.3f %.3f %.3f RG 0.5 w %.2f %.2f m %.2f %.2f l S Q"
                "\nq 0.55 0.58 0.62 rg BT /%s 7.5 Tf 1 0 0 1 %.2f %.2f Tm (%s) Tj ET Q"
                % (*RULE, ML, MB - 14, PW - MR, MB - 14,
                   F_REG, PW - MR - w, MB - 26, esc(lbl))
            )

    # ----------------------------------------------------------------- primitives
    def text(self, s, x, y, size, font=F_REG, color=INK):
        self.buf.append("q %.3f %.3f %.3f rg BT /%s %.2f Tf 1 0 0 1 %.2f %.2f Tm (%s) Tj ET Q"
                        % (*color, font, size, x, y, esc(s)))

    def rect(self, x, y, w, h, color, op="f"):
        pre = "%.3f %.3f %.3f rg" % color if op == "f" else "%.3f %.3f %.3f RG 0.6 w" % color
        self.buf.append("q %s %.2f %.2f %.2f %.2f re %s Q" % (pre, x, y, w, h, op))

    def hrule(self, color=RULE, pad=6.0):
        self.need(pad + 4)
        self.y -= pad
        self.buf.append("q %.3f %.3f %.3f RG 0.5 w %.2f %.2f m %.2f %.2f l S Q"
                        % (*color, ML, self.y, PW - MR, self.y))
        self.y -= pad

    # -------------------------------------------------------------------- blocks
    def cover(self, title, subtitle, meta_rows, verdict, verdict_color):
        self.y = PH - 150
        self.rect(ML, self.y + 52, 46, 3.2, ACCENT)
        for ln in wrap(title, 27, F_BOLD, CW):
            self.text(ln, ML, self.y, 27, F_BOLD)
            self.y -= 33
        self.y -= 2
        for ln in wrap(subtitle, 11.5, F_REG, CW):
            self.text(ln, ML, self.y, 11.5, F_REG, MUTED)
            self.y -= 16

        self.y -= 26
        bh = 30 + 15.5 * len(meta_rows)
        self.rect(ML, self.y - bh + 22, CW, bh, (0.972, 0.975, 0.980))
        self.rect(ML, self.y - bh + 22, 2.6, bh, ACCENT)
        yy = self.y + 6
        for k, v in meta_rows:
            self.text(k, ML + 16, yy, 9, F_BOLD)
            for i, ln in enumerate(wrap(v, 9, F_REG, CW - 150)):
                self.text(ln, ML + 132, yy - i * 11, 9, F_REG, INK)
            yy -= 15.5
        self.y = self.y - bh + 4

        self.y -= 30
        vlines = wrap(verdict, 11, F_BOLD, CW - 34)
        # 24pt of chrome above the first line, 14pt per line, 10pt of padding below.
        vh = 24 + 14 * len(vlines) + 10
        r, g, b = verdict_color
        tint = (min(1, r + 0.80 * (1 - r)), min(1, g + 0.80 * (1 - g)), min(1, b + 0.80 * (1 - b)))
        self.rect(ML, self.y - vh + 20, CW, vh, tint)
        self.rect(ML, self.y - vh + 20, 2.6, vh, verdict_color)
        self.text("VERDICT", ML + 16, self.y + 4, 8, F_BOLD, verdict_color)
        yy = self.y - 11
        for ln in vlines:
            self.text(ln, ML + 16, yy, 11, F_BOLD, INK)
            yy -= 14
        self.y = self.y - vh - 6

    def h1(self, s):
        self.need(58)
        self.y -= 16
        self.rect(ML, self.y + 15, 26, 2.6, ACCENT)
        self.y -= 4
        for ln in wrap(s, 16.5, F_BOLD, CW):
            self.text(ln, ML, self.y, 16.5, F_BOLD)
            self.y -= 21
        self.y -= 5

    def h2(self, s):
        self.need(40)
        self.y -= 11
        for ln in wrap(s, 12, F_BOLD, CW):
            self.text(ln, ML, self.y, 12, F_BOLD)
            self.y -= 16
        self.y -= 3

    def para(self, s, size=9.4, color=INK, gap=4.0, font=F_REG, indent=0.0):
        lh = size * 1.46
        for ln in wrap(s, size, font, CW - indent):
            self.need(lh)
            self.text(ln, ML + indent, self.y, size, font, color)
            self.y -= lh
        self.y -= gap

    def bullets(self, items, size=9.4, gap=3.0):
        lh = size * 1.46
        for it in items:
            lines = wrap(it, size, F_REG, CW - 16)
            for i, ln in enumerate(lines):
                self.need(lh)
                if i == 0:
                    self.text("-", ML + 3, self.y, size, F_BOLD, MUTED)
                self.text(ln, ML + 16, self.y, size, F_REG)
                self.y -= lh
            self.y -= 1.5
        self.y -= gap

    def kv(self, pairs, keyw=118, size=9.2):
        lh = size * 1.5
        for k, v in pairs:
            lines = wrap(v, size, F_REG, CW - keyw)
            self.need(lh * len(lines))
            self.text(k, ML, self.y, size, F_BOLD)
            for i, ln in enumerate(lines):
                self.text(ln, ML + keyw, self.y - i * lh, size, F_REG)
            self.y -= lh * len(lines)
        self.y -= 4

    def finding_head(self, fid, sev, title):
        self.need(50)
        self.y -= 10
        c = SEV[sev]
        bw = twidth(sev, 7.6, F_BOLD) + 14
        self.rect(ML, self.y - 3.5, bw, 13.5, c)
        self.text(sev, ML + 7, self.y, 7.6, F_BOLD, (1, 1, 1))
        self.text(fid, ML + bw + 9, self.y, 9.6, F_BOLD, c)
        off = bw + 9 + twidth(fid, 9.6, F_BOLD) + 8
        first = wrap(title, 11.4, F_BOLD, CW - off)
        self.text(first[0], ML + off, self.y, 11.4, F_BOLD)
        self.y -= 16
        if len(first) > 1:
            for ln in wrap(" ".join(first[1:]), 11.4, F_BOLD, CW):
                self.text(ln, ML, self.y, 11.4, F_BOLD)
                self.y -= 15
        self.y -= 3

    def code(self, lines, size=7.7, caption=None):
        lh = size * 1.42
        pad = 7.0
        flat = []
        for ln in lines:
            ln = ln.replace("\t", "    ")
            maxc = int((CW - 2 * pad - 6) / (size * WF[F_MONO]))
            if len(ln) <= maxc:
                flat.append(ln)
            else:
                while len(ln) > maxc:
                    cut = ln.rfind(" ", 0, maxc)
                    cut = cut if cut > maxc * 0.55 else maxc
                    flat.append(ln[:cut])
                    ln = "  " + ln[cut:].lstrip()
                flat.append(ln)
        h = lh * len(flat) + 2 * pad
        self.need(h + (12 if caption else 0) + 6)
        if caption:
            self.text(caption, ML, self.y, 7.9, F_BOLD, MUTED)
            self.y -= 11.5
        top = self.y + size
        self.rect(ML, top - h, CW, h, (0.965, 0.968, 0.973))
        self.rect(ML, top - h, 2.2, h, (0.78, 0.80, 0.83))
        yy = top - pad - size * 0.92
        for ln in flat:
            self.text(ln, ML + pad + 5, yy, size, F_MONO, (0.13, 0.14, 0.16))
            yy -= lh
        self.y = top - h - 8

    def table(self, headers, rows, widths, size=8.4, zebra=True):
        lh = size * 1.42
        pad = 5.0
        cols = [w / sum(widths) * CW for w in widths]

        def rowh(cells):
            n = 1
            for c, w in zip(cells, cols):
                n = max(n, len(wrap(str(c), size, F_REG, w - 2 * pad)))
            return n * lh + 7

        self.need(rowh(headers) + 4)
        hh = rowh(headers)
        self.rect(ML, self.y - hh + lh, CW, hh, (0.925, 0.933, 0.945))
        x = ML
        for c, w in zip(headers, cols):
            for i, ln in enumerate(wrap(str(c), size, F_BOLD, w - 2 * pad)):
                self.text(ln, x + pad, self.y - i * lh, size, F_BOLD)
            x += w
        self.y -= hh

        for ri, r in enumerate(rows):
            h = rowh(r)
            if self.y - h < MB:
                self._new_page()
                self.rect(ML, self.y - hh + lh, CW, hh, (0.925, 0.933, 0.945))
                x = ML
                for c, w in zip(headers, cols):
                    for i, ln in enumerate(wrap(str(c), size, F_BOLD, w - 2 * pad)):
                        self.text(ln, x + pad, self.y - i * lh, size, F_BOLD)
                    x += w
                self.y -= hh
            if zebra and ri % 2 == 0:
                self.rect(ML, self.y - h + lh, CW, h, (0.977, 0.980, 0.985))
            x = ML
            for ci, (c, w) in enumerate(zip(r, cols)):
                s = str(c)
                col = INK
                fnt = F_REG
                if ci == 0 and s in SEV:
                    col, fnt = SEV[s], F_BOLD
                for i, ln in enumerate(wrap(s, size, fnt, w - 2 * pad)):
                    self.text(ln, x + pad, self.y - i * lh, size, fnt, col)
                x += w
            self.buf.append("q %.3f %.3f %.3f RG 0.4 w %.2f %.2f m %.2f %.2f l S Q"
                            % (*RULE, ML, self.y - h + lh - 2, PW - MR, self.y - h + lh - 2))
            self.y -= h
        self.y -= 8

    # ------------------------------------------------------------------ pdf out
    def _write(self, path: Path, title: str):
        objs, page_ids = [], []
        n_pages = len(self.pages)
        # 1=catalog 2=pages 3..6=fonts 7=info ; pages start at 8
        first = 8
        for i in range(n_pages):
            page_ids.append(first + i * 2)

        objs.append((1, "<< /Type /Catalog /Pages 2 0 R >>"))
        kids = " ".join("%d 0 R" % p for p in page_ids)
        objs.append((2, "<< /Type /Pages /Count %d /Kids [%s] >>" % (n_pages, kids)))
        fonts = [(3, "Helvetica"), (4, "Helvetica-Bold"),
                 (5, "Courier"), (6, "Helvetica-Oblique")]
        for oid, base in fonts:
            objs.append((oid, "<< /Type /Font /Subtype /Type1 /BaseFont /%s "
                              "/Encoding /WinAnsiEncoding >>" % base))
        objs.append((7, "<< /Title (%s) /Producer (SlideFun Audit Generator) >>" % esc(title)))

        for i, content in enumerate(self.pages):
            pid, cid = page_ids[i], page_ids[i] + 1
            objs.append((pid,
                         "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] "
                         "/Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R >> >> "
                         "/Contents %d 0 R >>" % (PW, PH, cid)))
            data = zlib.compress(content.encode("latin-1", "replace"))
            objs.append((cid, "<< /Length %d /Filter /FlateDecode >>" % len(data), data))

        objs.sort(key=lambda o: o[0])
        out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
        offsets = {}
        for o in objs:
            oid = o[0]
            offsets[oid] = len(out)
            out += ("%d 0 obj\n%s\n" % (oid, o[1])).encode("latin-1")
            if len(o) == 3:
                out += b"stream\n" + o[2] + b"\nendstream\n"
            out += b"endobj\n"

        maxid = max(offsets)
        xref = len(out)
        out += ("xref\n0 %d\n" % (maxid + 1)).encode()
        out += b"0000000000 65535 f \n"
        for i in range(1, maxid + 1):
            out += ("%010d 00000 n \n" % offsets.get(i, 0)).encode()
        out += ("trailer\n<< /Size %d /Root 1 0 R /Info 7 0 R >>\nstartxref\n%d\n%%%%EOF\n"
                % (maxid + 1, xref)).encode()
        path.write_bytes(bytes(out))
        return path
