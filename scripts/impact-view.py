#!/usr/bin/env python3
"""Gera o HTML do /impact:session: diff lado a lado por arquivo e, por função alterada, o que mudou e quem chama.

Uso: impact-view.py [--staged] <session_id>
Lê $IMPACT_DIR (padrão /tmp/impact): "antes" = <sid>.base/ (arquivos de <sid>.base.new entram com antes vazio)
e o manifesto <sid>.session.json; escreve <sid>.session.html.
Com --staged (rodar dentro do repositório): "antes" = HEAD, "depois" e trechos dos chamadores = stage do git,
arquivos = os do stage; manifesto <sid>.staged.json, saída <sid>.staged.html. Não escreve no git nem nos arquivos.
Imprime o link file:// e o caminho do HTML; sem nenhuma alteração, não gera nada.
"""
import difflib, html, json, os, re, shutil, subprocess, sys

CSS = """:root{color-scheme:light;--bg:#fff;--fg:#222;--line:#ccc;--muted:#777;--code:#f5f5f5;--add:#b7f0c0;--chg:#ffeb99;--sub:#ffc9c9;--hl:#ffe58a;--ok:#1b6e1b}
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
.cut{border:1px solid var(--line);border-radius:6px;padding:.6rem;margin-bottom:.8rem}
.caller{margin:.5rem 0 0 .5rem}pre{background:var(--code);padding:.4rem;margin:.2rem 0;overflow:auto;font-size:12px}
mark{background:var(--hl);color:inherit}.muted{color:var(--muted)}
.badge{font-size:12px;border:1px solid;border-radius:4px;padding:0 .3rem;color:var(--ok)}""".replace(
    "@DARK@", "color-scheme:dark;--bg:#16181d;--fg:#e4e6eb;--line:#3a3f4b;--muted:#9aa0ac;--code:#20242c;--add:#1f5a2c;--chg:#6b5a12;--sub:#6a2323;--hl:#7a6a10;--ok:#5fd070")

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


def git_show(root, spec):
    r = subprocess.run(["git", "-C", root, "show", spec], capture_output=True)
    return r.stdout if r.returncode == 0 else b""  # fora do HEAD/stage (novo, apagado): vazio


def staged_reader(root, spec):
    """Leitor de linhas no lugar de read_lines: caminho absoluto -> conteúdo de `git show <spec>:<rel>`."""
    return lambda path: git_show(root, f"{spec}:{os.path.relpath(path, root)}").decode("utf-8", "replace").splitlines()


def snippet(path, line, ctx=3, read=read_lines):
    lines = read(path)
    lo, hi = max(1, line - ctx), min(len(lines), line + ctx)
    out = [f"{n:>5} {esc(lines[n - 1])}" for n in range(lo, hi + 1)]
    return "\n".join(f"<mark>{t}</mark>" if n == line else t for n, t in zip(range(lo, hi + 1), out))


def cut_card(c, fid="", rows=(), read=read_lines):
    head = f"<b>{esc(c.get('function', ''))}</b> <span class=\"badge\">alterado</span>"
    line = c.get("line")
    if type(line) is int and str(line) in rows:  # int de verdade (não bool) e linha presente no diff; senão, sem link
        head += f' <a data-line="{line}" href="#{fid}">ver no diff</a>'
    parts = [f"<div class=cut>{head}<div>{esc(c.get('reason', ''))}</div>"]
    callers = c.get("callers") or []
    if not callers:
        parts.append("<div class=muted>nenhum chamador encontrado</div>")
    for k in callers:
        f, ln = k.get("file", ""), int(k.get("line", 0))
        parts.append(f"<div class=caller><b>{esc(k.get('method', '?'))}</b> "
                     f"<span class=muted>{esc(f)}:{ln}</span><div>{esc(k.get('impact', ''))}</div>"
                     f"<pre>{snippet(f, ln, read=read)}</pre></div>")
    return "".join(parts) + "</div>"


def main(sid, staged=False):
    base = os.environ.get("IMPACT_DIR", "/tmp/impact")
    mode = "staged" if staged else "session"
    before_dir = os.path.join(base, sid + ".base")
    try:
        with open(os.path.join(base, f"{sid}.{mode}.json"), encoding="utf-8") as f:
            data = json.load(f)
        cuts = data.get("cuts", []) if isinstance(data, dict) else None
        if not isinstance(cuts, list):
            print("aviso: manifesto sem lista 'cuts', ignorado", file=sys.stderr)
            cuts = []
    except (OSError, ValueError):
        cuts = []
    ok = [c for c in cuts if isinstance(c, dict) and c.get("file")]
    if len(ok) != len(cuts):
        print(f"aviso: {len(cuts) - len(ok)} entrada(s) do manifesto sem 'file' ignorada(s)", file=sys.stderr)
    cuts = ok

    files = {c["file"] for c in cuts if c.get("file")}
    read_before, read_after = lambda p: read_lines(before_dir + p), read_lines
    binary = set()
    if staged:
        r = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if r.returncode:
            sys.exit("fora de um repositório git")
        root = r.stdout.strip()
        stat = subprocess.run(["git", "-C", root, "diff", "--cached", "--no-renames", "--numstat", "-z"],
                              capture_output=True, text=True).stdout.split("\0")
        for entry in filter(None, stat):  # "<add>\t<del>\t<caminho>"; binário: "-\t-\t<caminho>"
            add, _, rel = entry.split("\t", 2)
            files.add(os.path.join(root, rel))
            if add == "-":
                binary.add(os.path.join(root, rel))
        read_before, read_after = staged_reader(root, "HEAD"), staged_reader(root, "")
    else:
        for root, _, names in os.walk(before_dir):
            files |= {"/" + os.path.relpath(os.path.join(root, n), before_dir) for n in names}
        files |= set(read_lines(os.path.join(base, sid + ".base.new")))  # criados pela sessão: antes vazio

    sections, nav, changed = [], [], False
    for n, path in enumerate(sorted(files)):
        a, b = ([], []) if path in binary else (read_before(path), read_after(path))
        mine = [c for c in cuts if c.get("file") == path]
        fid = f"f{n}"
        nav.append(f'<a href="#{fid}">{esc(path)}</a>')
        if a == b and not mine and path not in binary:
            sections.append(f"<details id={fid}><summary><code>{esc(path)}</code>: sem alteração</summary></details>")
            continue
        changed |= a != b or path in binary
        table = ("<p class=muted>binário, sem diff</p>" if path in binary else
                 difflib.HtmlDiff(wrapcolumn=80).make_table(a, b, "antes", "depois", context=True, numlines=3)
                 if a != b else "<p class=muted>sem alteração no arquivo</p>")
        rows = set(re.findall(r'id="to\d+_(\d+)"', table))
        cards = "".join(cut_card(c, fid, rows, read_after) for c in mine)
        sections.append(f"<details id={fid} open><summary>{esc(path)}</summary><div class=wrap><div class=diff>{table}</div>"
                        f"<div class=cuts>{cards}</div></div></details>")

    counts = plural(len(cuts), "alteração", "alterações")
    summary = f"<p class=summary>{plural(len(files), 'arquivo', 'arquivos')} · {counts}</p><nav>{''.join(nav)}</nav>"

    if not cuts and not changed:
        print("nenhuma alteração", file=sys.stderr)
        return
    out = os.path.join(base, f"{sid}.{mode}.html")
    with open(out, "w", encoding="utf-8") as f:
        f.write(f"<!doctype html><meta charset=utf-8><title>impact {esc(sid)}</title>"
                f"<style>{CSS}</style><script>{JS}</script>"
                f"<h1>impact<button id=theme type=button>alternar tema</button></h1>{summary}{''.join(sections)}")
    url = "file://" + out
    if shutil.which("wslpath"):
        w = subprocess.run(["wslpath", "-w", out], capture_output=True, text=True).stdout.strip()
        if w:
            url = "file:" + w.replace("\\", "/")  # \\wsl.localhost\Distro\... -> file://wsl.localhost/Distro/...
    print(url)
    print(out)


if __name__ == "__main__":
    args = sys.argv[1:]
    staged = args[:1] == ["--staged"]
    if len(args) != 1 + staged:
        sys.exit("uso: impact-view.py [--staged] <session_id>")
    main(args[-1], staged)
