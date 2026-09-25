#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build LDPC_MATLAB母源导读.html from the sibling markdown."""
from __future__ import print_function

import html
import re
from pathlib import Path


def inline(s):
    s = html.escape(s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', s)
    return s


def convert(md_text):
    out = []
    in_code = False
    code_lang = ""
    code_buf = []
    in_table = False
    table_rows = []

    def flush_table():
        if not table_rows:
            return
        out.append("<table>")
        for ri, row in enumerate(table_rows):
            cells = [c.strip() for c in row.strip().strip("|").split("|")]
            if ri == 1 and all(set(c) <= set("-: ") for c in cells):
                continue
            tag = "th" if ri == 0 else "td"
            out.append(
                "<tr>"
                + "".join("<%s>%s</%s>" % (tag, inline(c), tag) for c in cells)
                + "</tr>"
            )
        out.append("</table>")
        table_rows[:] = []

    for line in md_text.splitlines():
        if line.startswith("```") and not in_code:
            flush_table()
            in_code = True
            code_lang = line[3:].strip()
            code_buf = []
            continue
        if line.startswith("```") and in_code:
            out.append(
                '<pre class="code %s"><code>%s</code></pre>'
                % (code_lang or "text", html.escape("\n".join(code_buf)))
            )
            in_code = False
            continue
        if in_code:
            code_buf.append(line)
            continue
        if line.strip().startswith("|") and line.count("|") >= 2:
            in_table = True
            table_rows.append(line)
            continue
        if in_table:
            flush_table()
            in_table = False
        if line.startswith("# "):
            out.append("<h1>%s</h1>" % inline(line[2:]))
        elif line.startswith("## "):
            out.append("<h2>%s</h2>" % inline(line[3:]))
        elif line.startswith("### "):
            out.append("<h3>%s</h3>" % inline(line[4:]))
        elif line.strip() == "---":
            out.append("<hr/>")
        elif line.startswith("- "):
            out.append("<li>%s</li>" % inline(line[2:]))
        elif line.strip() == "":
            out.append("")
        else:
            out.append("<p>%s</p>" % inline(line))
    flush_table()

    body = []
    in_ul = False
    for item in out:
        if item.startswith("<li>"):
            if not in_ul:
                body.append("<ul>")
                in_ul = True
            body.append(item)
        else:
            if in_ul:
                body.append("</ul>")
                in_ul = False
            body.append(item)
    if in_ul:
        body.append("</ul>")
    return "\n".join(body)


def main():
    here = Path(__file__).resolve().parent
    md_path = here / "LDPC_MATLAB母源导读.md"
    html_path = here / "LDPC_MATLAB母源导读.html"
    body = convert(md_path.read_text(encoding="utf-8"))
    # drop duplicate title h1; header already has it
    body = re.sub(r"<h1>.*?</h1>\s*", "", body, count=1)
    page = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1"/>
<title>LDPC MATLAB 母源导读</title>
<style>
:root { --bg:#f6f4ef; --ink:#1c1917; --acc:#9a3412; --code:#1e293b; }
body { margin:0; font:16px/1.65 "Source Han Sans SC","Noto Sans SC",sans-serif;
       background:var(--bg); color:var(--ink); }
header { background:#1c1917; color:#fafaf9; padding:28px 8vw 24px; }
header p { color:#d6d3d1; max-width:72rem; margin:0.4rem 0 0; }
.badge { display:inline-block; background:#ea580c; color:#fff; font-size:12px;
         letter-spacing:.08em; padding:3px 8px; border-radius:4px; }
main { max-width:52rem; margin:0 auto; padding:28px 20px 80px; }
h2 { margin-top:2.4rem; padding-top:.6rem; border-top:1px solid #e7e5e4; color:var(--acc); }
h3 { margin-top:1.4rem; }
p, li { color:#292524; }
code { font-family:Consolas,"Sarasa Mono SC",monospace; font-size:.9em;
       background:#efeae4; padding:.1em .35em; border-radius:3px; }
pre.code { background:var(--code); color:#e2e8f0; padding:14px 16px; overflow:auto;
           border-radius:8px; font-size:13px; line-height:1.45; }
pre.code code { background:none; color:inherit; padding:0; }
table { border-collapse:collapse; width:100%%; background:#fff; margin:1rem 0; font-size:14.5px; }
th, td { border:1px solid #d6d3d1; padding:8px 10px; text-align:left; vertical-align:top; }
th { background:#fff7ed; }
hr { border:0; border-top:1px solid #d6d3d1; margin:2rem 0; }
a { color:#9a3412; }
</style>
</head>
<body>
<header>
<span class="badge">GOLD SOURCE</span>
<h1 style="margin:10px 0 0;font-size:1.85rem;">LDPC MATLAB 母源导读</h1>
<p>MATLAB 是金标与出发点。Python / Verilog / RRAM 只能等价实现。
原文来自 <code>LDPC_matlab/LDPC/*.m</code>。对应 Markdown：<code>LDPC_MATLAB母源导读.md</code>。</p>
</header>
<main>
%s
</main>
</body>
</html>
""" % body
    html_path.write_text(page, encoding="utf-8")
    print("wrote", html_path)


if __name__ == "__main__":
    main()
