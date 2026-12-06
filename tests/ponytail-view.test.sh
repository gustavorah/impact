#!/usr/bin/env bash
# Testes do ponytail-view.py: snapshot + manifesto de exemplo, verifica o HTML gerado.
SCRIPT="$(dirname "$(readlink -f "$0")")/../scripts/ponytail-view.py"
fail=0
T=$(mktemp -d -p /var/tmp); trap 'rm -rf "$T"' EXIT
export PONYTAIL_AUTO_DIR="$T/state"
check() { # nome condição(0=ok)
  if [ "$2" == 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi
}
has() { grep -qF -- "$1" "$PONYTAIL_AUTO_DIR/s1.html"; echo $?; }

mkdir -p "$T/proj" "$PONYTAIL_AUTO_DIR"
printf 'function soma(a, b) {\n  const r = a + b;\n  return r;\n}\n' >"$T/proj/a.js"
printf 'const x = 1;\n' >"$T/proj/igual.js"
printf 'l1\nl2\nl3\nconst t = soma(1, 2); // <script>\nl5\n' >"$T/proj/b.js"
mkdir -p "$PONYTAIL_AUTO_DIR/s1.before"
cp --parents "$T/proj/a.js" "$T/proj/igual.js" "$PONYTAIL_AUTO_DIR/s1.before/"
printf 'function soma(a, b) {\n  return a + b;\n}\n' >"$T/proj/a.js"
jq -n --arg a "$T/proj/a.js" --arg b "$T/proj/b.js" '{cuts:[
  {file:$a,function:"soma",line:2,reason:"variável temporária <r> inútil",callers:[{method:"total",file:$b,line:4,impact:"continua igual"}]},
  {file:$a,function:"velha",line:40,reason:"remover exigiria mudar b.js",skipped:true,callers:[]},
  {file:$a,function:"outra",reason:"redundante",skipped:false,callers:[]}]}' >"$PONYTAIL_AUTO_DIR/s1.cuts.json"

out=$(python3 -I "$SCRIPT" s1)
check "imprime o caminho do HTML" "$([ "$(tail -1 <<<"$out")" == "$PONYTAIL_AUTO_DIR/s1.html" ]; echo $?)"
check "imprime um link file:" "$([[ $(head -1 <<<"$out") == file:* ]]; echo $?)"
check "diff lado a lado com antes e depois" "$(has 'const&nbsp;r&nbsp;=&nbsp;a')"
check "linha nova aparece" "$(has 'a&nbsp;+&nbsp;b</span>;')"
check "motivo do corte, escapado" "$(has 'variável temporária &lt;r&gt; inútil')"
check "chamador: método e arquivo:linha" "$(has "<b>total</b> <span class=muted>$T/proj/b.js:4</span>")"
check "trecho do chamador escapado e marcado" "$(has '<mark>    4 const t = soma(1, 2); // &lt;script&gt;</mark>')"
check "só o script embutido; o <script> do manifesto fica escapado" "$([ "$(grep -o '<script>' "$PONYTAIL_AUTO_DIR/s1.html" | wc -l)" == 1 ]; echo $?)"
check "corte pulado: selo pulado" "$(has '<b>velha</b> <span class="badge pulado">pulado</span>')"
check "skipped false: selo auto-aplicado" "$(has '<b>outra</b> <span class="badge">auto-aplicado</span>')"
check "sem o campo skipped: selo auto-aplicado" "$(has '<b>soma</b> <span class="badge">auto-aplicado</span>')"
check "arquivo sem corte em uma linha" "$(has "$T/proj/igual.js</code>: sem cortes")"

check "resumo com contagens" "$(has '2 arquivos · 3 cortes (2 auto-aplicados, 1 pulado)')"
check "índice com âncora por arquivo" "$(has '<nav><a href="#f0">'; )"
check "arquivo com corte vem aberto" "$(has '<details id=f0 open>')"
check "arquivo sem corte vem recolhido" "$(has '<details id=f1><summary><code>')"
check "cartão com line leva ao arquivo e à linha" "$(has 'data-line="2" href="#f0"')"
check "o id da linha 2 existe no diff" "$(grep -qE 'id="to[0-9]+_2"' "$PONYTAIL_AUTO_DIR/s1.html"; echo $?)"
check "só o cartão com line tem link" "$([ "$(grep -o 'data-line=' "$PONYTAIL_AUTO_DIR/s1.html" | wc -l)" == 1 ]; echo $?)"
check "nenhum recurso externo carregado" "$(! grep -qE '(src|href)=.?https?:|@import|url\(' "$PONYTAIL_AUTO_DIR/s1.html"; echo $?)"
check "tema escuro e coluna única em tela estreita" "$(( $(has 'prefers-color-scheme:dark') + $(has 'max-width:900px') ))"
check "botão de alternar tema, claro e escuro forçáveis" "$(( $(has '<button id=theme') + $(has ':root[data-theme=dark]{color-scheme:dark') + $(has ':root:not([data-theme=light]){color-scheme:dark') ))"

rm -rf "$PONYTAIL_AUTO_DIR"; mkdir -p "$PONYTAIL_AUTO_DIR/s2.before"
cp --parents "$T/proj/igual.js" "$PONYTAIL_AUTO_DIR/s2.before/"
out=$(python3 -I "$SCRIPT" s2 2>/dev/null)
check "sem cortes: não gera HTML nem link" "$([ -z "$out" ] && [ ! -e "$PONYTAIL_AUTO_DIR/s2.html" ]; echo $?)"

# Modo impact: baseline em .base/, arquivo novo em .base.new, selo "alterado", artefatos do trim intocados.
rm -rf "$PONYTAIL_AUTO_DIR"; mkdir -p "$PONYTAIL_AUTO_DIR/s3.base"
printf 'function soma(a, b) {\n  const r = a + b;\n  return r;\n}\n' >"$T/proj/a.js"
cp --parents "$T/proj/a.js" "$T/proj/igual.js" "$PONYTAIL_AUTO_DIR/s3.base/"
printf 'function soma(a, b) {\n  return a + b;\n}\n' >"$T/proj/a.js"
printf 'function nova() {}\n' >"$T/proj/nova.js"; echo "$T/proj/nova.js" >"$PONYTAIL_AUTO_DIR/s3.base.new"
jq -n --arg a "$T/proj/a.js" --arg b "$T/proj/b.js" '{cuts:[
  {file:$a,function:"soma",reason:"agora retorna direto",callers:[{method:"total",file:$b,line:4,impact:"continua igual"}]}]}' >"$PONYTAIL_AUTO_DIR/s3.impact.json"
out=$(python3 -I "$SCRIPT" s3 impact); H="$PONYTAIL_AUTO_DIR/s3.impact.html"
check "impact: imprime o caminho de .impact.html" "$([ "$(tail -1 <<<"$out")" == "$H" ]; echo $?)"
check "impact: antes vem do baseline" "$(grep -qF 'const&nbsp;r&nbsp;=&nbsp;a' "$H"; echo $?)"
check "impact: selo alterado" "$(grep -qF '<b>soma</b> <span class="badge">alterado</span>' "$H"; echo $?)"
check "impact: arquivo novo aparece" "$(grep -qF 'function&nbsp;nova' "$H"; echo $?)"
check "impact: arquivo sem mudança diz sem alteração" "$(grep -qF "$T/proj/igual.js</code>: sem alteração" "$H"; echo $?)"
check "impact: resumo" "$(grep -qF '3 arquivos · 1 alteração' "$H"; echo $?)"
check "impact: ids de linha distintos entre arquivos" "$([ "$(grep -o 'id="to[0-9]*_1"' "$H" | sort -u | wc -l)" -ge 2 ]; echo $?)"
check "impact: não escreve o HTML do trim" "$([ ! -e "$PONYTAIL_AUTO_DIR/s3.html" ]; echo $?)"

exit $fail
