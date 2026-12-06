#!/usr/bin/env python3
"""Gera o HTML do passe ponytail: diff lado a lado por arquivo e, por corte, motivo e quem chama.

Uso: ponytail-view.py <session_id> [impact]
Lê $PONYTAIL_AUTO_DIR (padrão /tmp/ponytail-auto): <sid>.before/ (snapshot) e <sid>.cuts.json (manifesto).
Modo impact: "antes" = <sid>.base/ (arquivos de <sid>.base.new entram com antes vazio), manifesto <sid>.impact.json, saída <sid>.impact.html, selo "alterado".
Imprime o link file:// e o caminho do HTML; sem nenhum corte, não gera nada.
"""
import difflib, html, json, os, re, shutil, subprocess, sys

CSS = """:root{color-scheme:light;--bg:#fff;--fg:#222;--line:#ccc;--muted:#777;--code:#f5f5f5;--add:#b7f0c0;--chg:#ffeb99;--sub:#ffc9c9;--warn:#fffaf0;--hl:#ffe58a;--ok:#1b6e1b;--skip:#8a5a00}
@media (prefers-color-scheme:dark){:root:not([data-theme=light]){@DARK@}}
:root[data-theme=dark]{@DARK@}
button#theme{font:inherit;font-size:12px;margin-left:1rem;padding:.2rem .6rem;border:1px solid var(--line);border-radius:4px;background:var(--code);color:var(--fg);cursor:pointer;vertical-align:middle}
body{font:14px system-ui,sans-serif;margin:1.5rem;background:var(--bg);color:var(--fg)}
a{color:inherit}.summary{font-weight:600}nav{display:flex;flex-wrap:wrap;gap:.4rem 1rem;margin-bottom:1rem;font-family:monospace}
details{border-top:1px solid var(--line);padding:.5rem 0}summary{cursor:pointer;font:600 14px monospace;padding:.2rem 0}
.wrap{display:flex;gap:1rem;align-items:flex-start;margin-top:.5rem}.diff{flex:3;overflow:auto;min-width:0}.cuts{flex:2;min-width:0}
@media (max-width:900px){.wrap{flex-direction:column}.diff,.cuts{flex:none;width:100%}}
table.diff{font:12px/1.5 monospace;border-collapse:collapse;width:100%}table.diff td{white-space:pre-wrap;word-break:break-word;vertical-align:top;padding:0 .4rem}
.diff_header{color:var(--muted);text-align:right;width:3em;user-select:none}.diff_next{display:none}
.diff_add{background:var(--add)}.diff_chg{background:var(--chg)}.diff_sub{background:var(--sub)}
tr.target td{outline:2px solid #e0a000;background:var(--hl)}
.cut{border:1px solid var(--line);border-radius:6px;padding:.6rem;margin-bottom:.8rem}.skipped{border-color:#e0a000;background:var(--warn)}
.caller{margin:.5rem 0 0 .5rem}pre{background:var(--code);padding:.4rem;margin:.2rem 0;overflow:auto;font-size:12px}
mark{background:var(--hl);color:inherit}.muted{color:var(--muted)}
.badge{font-size:12px;border:1px solid;border-radius:4px;padding:0 .3rem;color:var(--ok)}.badge.pulado{color:var(--skip)}""".replace(
    "@DARK@", "color-scheme:dark;--bg:#16181d;--fg:#e4e6eb;--line:#3a3f4b;--muted:#9aa0ac;--code:#20242c;--add:#1f5a2c;--chg:#6b5a12;--sub:#6a2323;--warn:#2b2412;--hl:#7a6a10;--ok:#5fd070;--skip:#e5b83a")

# Cartão com data-line: abre o arquivo, rola até a linha do lado "depois" e a destaca. Sem JS, o href leva ao arquivo.
JS = """const R=document.documentElement;try{const t=localStorage.getItem('theme');if(t)R.dataset.theme=t}catch(_){}
document.addEventListener('click',e=>{if(e.target.closest('#theme')){const cur=R.dataset.theme||(matchMedia('(prefers-color-scheme:dark)').matches?'dark':'light'),next=cur=='dark'?'light':'dark';
R.dataset.theme=next;try{localStorage.setItem('theme',next)}catch(_){}return}
const a=e.target.closest('a[data-line]');if(!a||e.ctrlKey||e.metaKey||e.shiftKey||e.button)return;
const d=document.querySelector(a.getAttribute('href'));if(!d)return;d.open=true;
const td=d.querySelector('td[id^="to"][id$="_'+a.dataset.line+'"]'),tr=td&&td.parentElement;
document.querySelectorAll('tr.target').forEach(r=>r.classList.remove('target'));
if(tr){e.preventDefault();tr.classList.add('target');tr.scrollIntoView({block:'center'})}});"""

esc = html.escape


def plural(n, one, many):
    return f"{n} {one if n == 1 else many}"


def read_lines(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read().splitlines()
    except OSError:
        return []


def snippet(path, line, ctx=3):
    lines = read_lines(path)
    lo, hi = max(1, line - ctx), min(len(lines), line + ctx)
    out = [f"{n:>5} {esc(lines[n - 1])}" for n in range(lo, hi + 1)]
    return "\n".join(f"<mark>{t}</mark>" if n == line else t for n, t in zip(range(lo, hi + 1), out))


def cut_card(c, label="auto-aplicado", fid="", rows=()):
    status, extra = ("pulado", " pulado") if c.get("skipped") else (label, "")
    head = f"<b>{esc(c.get('function', ''))}</b> <span class=\"badge{extra}\">{status}</span>"
    line = c.get("line")
    if type(line) is int and str(line) in rows:  # int de verdade (não bool) e linha presente no diff; senão, sem link
        head += f' <a data-line="{line}" href="#{fid}">ver no diff</a>'
    parts = [f"<div class='cut{' skipped' if c.get('skipped') else ''}'>{head}<div>{esc(c.get('reason', ''))}</div>"]
    callers = c.get("callers") or []
    if not callers:
        parts.append("<div class=muted>nenhum chamador encontrado</div>")
    for k in callers:
        f, ln = k.get("file", ""), int(k.get("line", 0))
        parts.append(f"<div class=caller><b>{esc(k.get('method', '?'))}</b> "
                     f"<span class=muted>{esc(f)}:{ln}</span><div>{esc(k.get('impact', ''))}</div>"
                     f"<pre>{snippet(f, ln)}</pre></div>")
    return "".join(parts) + "</div>"


def main(sid, impact=False):
    base = os.environ.get("PONYTAIL_AUTO_DIR", "/tmp/ponytail-auto")
    name = ".impact" if impact else ""
    before_dir = os.path.join(base, sid + (".base" if impact else ".before"))
    try:
        with open(os.path.join(base, sid + (".impact.json" if impact else ".cuts.json")), encoding="utf-8") as f:
            cuts = json.load(f).get("cuts", [])
    except (OSError, ValueError):
        cuts = []
    ok = [c for c in cuts if isinstance(c, dict) and c.get("file")]
    if len(ok) != len(cuts):
        print(f"aviso: {len(cuts) - len(ok)} entrada(s) do manifesto sem 'file' ignorada(s)", file=sys.stderr)
    cuts = ok

    files = {c["file"] for c in cuts if c.get("file")}
    for root, _, names in os.walk(before_dir):
        files |= {"/" + os.path.relpath(os.path.join(root, n), before_dir) for n in names}
    if impact:  # arquivos criados pela sessão: antes vazio
        files |= set(read_lines(os.path.join(base, sid + ".base.new")))

    sections, nav, changed = [], [], False
    for n, path in enumerate(sorted(files)):
        a, b = read_lines(before_dir + path), read_lines(path)
        mine = [c for c in cuts if c.get("file") == path]
        fid = f"f{n}"
        nav.append(f'<a href="#{fid}">{esc(path)}</a>')
        if a == b and not mine:
            sections.append(f"<details id={fid}><summary><code>{esc(path)}</code>: {'sem alteração' if impact else 'sem cortes'}</summary></details>")
            continue
        changed |= a != b
        table = (difflib.HtmlDiff(wrapcolumn=80).make_table(a, b, "antes", "depois", context=True, numlines=3)
                 if a != b else "<p class=muted>sem alteração no arquivo</p>")
        rows = set(re.findall(r'id="to\d+_(\d+)"', table))
        cards = "".join(cut_card(c, "alterado" if impact else "auto-aplicado", fid, rows) for c in mine)
        sections.append(f"<details id={fid} open><summary>{esc(path)}</summary><div class=wrap><div class=diff>{table}</div>"
                        f"<div class=cuts>{cards}</div></div></details>")

    skipped = sum(1 for c in cuts if c.get("skipped"))
    if impact:
        counts = plural(len(cuts), "alteração", "alterações")
    else:
        counts = f"{plural(len(cuts), 'corte', 'cortes')} ({plural(len(cuts) - skipped, 'auto-aplicado', 'auto-aplicados')}, {plural(skipped, 'pulado', 'pulados')})"
    summary = f"<p class=summary>{plural(len(files), 'arquivo', 'arquivos')} · {counts}</p><nav>{''.join(nav)}</nav>"

    if not cuts and not changed:
        print("nenhum corte", file=sys.stderr)
        return
    out = os.path.join(base, sid + name + ".html")
    with open(out, "w", encoding="utf-8") as f:
        f.write(f"<!doctype html><meta charset=utf-8><title>ponytail {esc(sid)}</title>"
                f"<style>{CSS}</style><script>{JS}</script>"
                f"<h1>ponytail-session<button id=theme type=button>alternar tema</button></h1>{summary}{''.join(sections)}")
    url = "file://" + out
    if shutil.which("wslpath"):
        w = subprocess.run(["wslpath", "-w", out], capture_output=True, text=True).stdout.strip()
        if w:
            url = "file:" + w.replace("\\", "/")  # \\wsl.localhost\Distro\... -> file://wsl.localhost/Distro/...
    print(url)
    print(out)


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3) or sys.argv[2:] not in ([], ["impact"]):
        sys.exit("uso: ponytail-view.py <session_id> [impact]")
    main(sys.argv[1], len(sys.argv) == 3)
