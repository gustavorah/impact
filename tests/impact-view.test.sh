#!/usr/bin/env bash
# Testes do impact-view.py: baseline + manifesto de exemplo, verifica o HTML gerado.
SCRIPT="$(dirname "$(readlink -f "$0")")/../scripts/impact-view.py"
fail=0
T=$(mktemp -d -p /var/tmp); trap 'rm -rf "$T"' EXIT
export IMPACT_DIR="$T/state"
check() { # nome condição(0=ok)
  if [ "$2" == 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi
}
H="$IMPACT_DIR/s1.session.html"
has() { grep -qF -- "$1" "$H"; echo $?; }

mkdir -p "$T/proj" "$IMPACT_DIR/s1.base"
printf 'function soma(a, b) {\n  const r = a + b;\n  return r;\n}\n' >"$T/proj/a.js"
printf 'const x = 1;\n' >"$T/proj/igual.js"
printf 'l1\nl2\nl3\nconst t = soma(1, 2); // <script>\nl5\n' >"$T/proj/b.js"
cp --parents "$T/proj/a.js" "$T/proj/igual.js" "$IMPACT_DIR/s1.base/"
printf 'function soma(a, b) {\n  return a + b;\n}\n' >"$T/proj/a.js"
printf 'function nova() {}\n' >"$T/proj/nova.js"; echo "$T/proj/nova.js" >"$IMPACT_DIR/s1.base.new"
jq -n --arg a "$T/proj/a.js" --arg b "$T/proj/b.js" '{cuts:[
  {file:$a,function:"soma",line:2,reason:"variável temporária <r> removida",callers:[{method:"total",file:$b,line:4,impact:"continua igual"}]},
  {file:$a,function:"velha",line:40,reason:"fora do contexto do diff",callers:[]}]}' >"$IMPACT_DIR/s1.session.json"

out=$(python3 -I "$SCRIPT" s1)
check "imprime o caminho do HTML" "$([ "$(tail -1 <<<"$out")" == "$H" ]; echo $?)"
check "imprime um link file:" "$([[ $(head -1 <<<"$out") == file:* ]]; echo $?)"
check "antes vem do baseline" "$(has 'const&nbsp;r&nbsp;=&nbsp;a')"
check "linha nova aparece" "$(has 'a&nbsp;+&nbsp;b</span>;')"
check "arquivo novo aparece com antes vazio" "$(has 'function&nbsp;nova')"
check "motivo escapado" "$(has 'variável temporária &lt;r&gt; removida')"
check "selo alterado" "$(has '<b>soma</b> <span class="badge">alterado</span>')"
check "chamador: método e arquivo:linha" "$(has "<b>total</b> <span class=muted>$T/proj/b.js:4</span>")"
check "trecho do chamador escapado e marcado" "$(has '<mark>    4 const t = soma(1, 2); // &lt;script&gt;</mark>')"
check "só o script embutido; o <script> do arquivo fica escapado" "$([ "$(grep -o '<script>' "$H" | wc -l)" == 1 ]; echo $?)"
check "arquivo sem mudança diz sem alteração" "$(has "$T/proj/igual.js</code>: sem alteração")"
check "resumo com contagens" "$(has '3 arquivos · 2 alterações')"
check "índice com âncora por arquivo" "$(has '<nav><a href="#f0">')"
check "arquivo alterado vem aberto" "$(has '<details id=f0 open>')"
check "arquivo sem mudança vem recolhido" "$(has '<details id=f1><summary><code>')"
check "cartão com line leva ao arquivo e à linha" "$(has 'data-line="2" href="#f0"')"
check "o id da linha 2 existe no diff" "$(grep -qE 'id="to[0-9]+_2"' "$H"; echo $?)"
check "line fora do diff não ganha link" "$([ "$(grep -o 'data-line=' "$H" | wc -l)" == 1 ]; echo $?)"
check "ids de linha distintos entre arquivos" "$([ "$(grep -o 'id="to[0-9]*_1"' "$H" | sort -u | wc -l)" -ge 2 ]; echo $?)"
check "nenhum recurso externo carregado" "$(! grep -qE '(src|href)=.?https?:|@import|url\(' "$H"; echo $?)"
check "tema escuro e coluna única em tela estreita" "$(( $(has 'prefers-color-scheme:dark') + $(has 'max-width:900px') ))"
check "botão de alternar tema, claro e escuro forçáveis" "$(( $(has '<button id=theme') + $(has ':root[data-theme=dark]{color-scheme:dark') + $(has ':root:not([data-theme=light]){color-scheme:dark') ))"
check "nenhum vestígio do trim" "$(! grep -qiE 'pulado|auto-aplicado' "$H"; echo $?)"

rm -rf "$IMPACT_DIR"; mkdir -p "$IMPACT_DIR/s2.base"
cp --parents "$T/proj/igual.js" "$IMPACT_DIR/s2.base/"
out=$(python3 -I "$SCRIPT" s2 2>/dev/null)
check "sem alteração: não gera HTML nem link" "$([ -z "$out" ] && [ ! -e "$IMPACT_DIR/s2.session.html" ]; echo $?)"

echo '[{"file":"x"}]' >"$IMPACT_DIR/s2.session.json"
python3 -I "$SCRIPT" s2 >/dev/null 2>&1
check "manifesto que não é objeto: sem traceback" "$?"

exit $fail
