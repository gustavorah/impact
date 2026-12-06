#!/usr/bin/env python3
"""Gera o HTML do passe ponytail: diff lado a lado por arquivo e, por corte, motivo e quem chama.

Uso: ponytail-view.py <session_id> [impact]
Lê $PONYTAIL_AUTO_DIR (padrão /tmp/ponytail-auto): <sid>.before/ (snapshot) e <sid>.cuts.json (manifesto).
Modo impact: "antes" = <sid>.base/ (arquivos de <sid>.base.new entram com antes vazio), manifesto <sid>.impact.json, saída <sid>.impact.html, selo "alterado".
Imprime o link file:// e o caminho do HTML; sem nenhum corte, não gera nada.
"""
import difflib, html, json, os, shutil, subprocess, sys

CSS = """body{font:14px system-ui,sans-serif;margin:1.5rem;color:#222}
h2{border-bottom:1px solid #ccc;padding-bottom:.3rem;font-family:monospace}
.wrap{display:flex;gap:1rem;align-items:flex-start}.diff{flex:3;overflow:auto}.cuts{flex:2}
table.diff{font:12px monospace;border-collapse:collapse;width:100%}table.diff td{white-space:pre-wrap;vertical-align:top}
.diff_header{color:#888;text-align:right}.diff_next{display:none}
.diff_add{background:#d4f8d4}.diff_chg{background:#fff3b0}.diff_sub{background:#ffd6d6}
.cut{border:1px solid #ccc;border-radius:6px;padding:.6rem;margin-bottom:.8rem}.skipped{border-color:#e0a000;background:#fffaf0}
.caller{margin:.5rem 0 0 .5rem}pre{background:#f5f5f5;padding:.4rem;margin:.2rem 0;overflow:auto;font-size:12px}
mark{background:#ffe58a}.muted{color:#777}
.badge{font-size:12px;border:1px solid;border-radius:4px;padding:0 .3rem;color:#1b6e1b}.badge.pulado{color:#8a5a00}"""

esc = html.escape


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


def cut_card(c, label="auto-aplicado"):
    status, extra = ("pulado", " pulado") if c.get("skipped") else (label, "")
    head = f"<b>{esc(c.get('function', ''))}</b> <span class=\"badge{extra}\">{status}</span>"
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

    files = {c["file"] for c in cuts if c.get("file")}
    for root, _, names in os.walk(before_dir):
        files |= {"/" + os.path.relpath(os.path.join(root, n), before_dir) for n in names}
    if impact:  # arquivos criados pela sessão: antes vazio
        files |= set(read_lines(os.path.join(base, sid + ".base.new")))

    sections, changed = [], False
    for path in sorted(files):
        a, b = read_lines(before_dir + path), read_lines(path)
        mine = [c for c in cuts if c.get("file") == path]
        if a == b and not mine:
            sections.append(f"<p class=muted><code>{esc(path)}</code>: {"sem alteração" if impact else "sem cortes"}</p>")
            continue
        changed |= a != b
        table = (difflib.HtmlDiff(wrapcolumn=80).make_table(a, b, "antes", "depois", context=True, numlines=3)
                 if a != b else "<p class=muted>sem alteração no arquivo</p>")
        sections.append(f"<h2>{esc(path)}</h2><div class=wrap><div class=diff>{table}</div>"
                        f"<div class=cuts>{''.join(cut_card(c, 'alterado' if impact else 'auto-aplicado') for c in mine)}</div></div>")

    if not cuts and not changed:
        print("nenhum corte", file=sys.stderr)
        return
    out = os.path.join(base, sid + name + ".html")
    with open(out, "w", encoding="utf-8") as f:
        f.write(f"<!doctype html><meta charset=utf-8><title>ponytail {esc(sid)}</title>"
                f"<style>{CSS}</style><h1>ponytail-session</h1>{''.join(sections)}")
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
