#!/usr/bin/env bash
# Testes do ponytail-auto.sh: JSON de evento no stdin, verifica a lista e o stdout.
SCRIPT="$(dirname "$(readlink -f "$0")")/../scripts/ponytail-auto.sh"
fail=0

setup() {
  T=$(mktemp -d -p /var/tmp); trap 'rm -rf "$T"' EXIT
  export HOME="$T/home" PONYTAIL_AUTO_DIR="$T/state"
  mkdir -p "$HOME/.claude" "$T/proj"
}
run() { printf '%s' "$2" | bash "$SCRIPT" "$1"; }
list() { cat "$PONYTAIL_AUTO_DIR/s1" 2>/dev/null; }
check() { # nome esperado obtido
  if [ "$2" == "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; echo "  esperado: [$2]"; echo "  obtido:   [$3]"; fail=1; fi
}
edit() { echo "{\"session_id\":\"s1\",\"cwd\":\"$T/proj\",\"tool_name\":\"$1\",\"tool_input\":{\"$3\":\"$2\"}}"; }

setup
run track "$(edit Write "$T/proj/a.js" file_path)"
check "Write de .js registra o caminho" "$T/proj/a.js" "$(list)"
run track "$(edit Edit "$T/proj/a.js" file_path)"
check "Editar de novo não duplica" "$T/proj/a.js" "$(list)"
for f in "$T/proj/README.md" "$T/proj/x.json" "$T/proj/c.yml" "$T/proj/composer.lock" "$T/proj/.env.local" "$T/proj/n.txt" "$HOME/.claude/x.js" "/tmp/x.js"; do
  run track "$(edit Write "$f" file_path)"
done
check "Não-código, ~/.claude e /tmp ficam de fora" "$T/proj/a.js" "$(list)"
run track "$(edit NotebookEdit "$T/proj/n.ipynb" notebook_path)"
check "NotebookEdit registra notebook_path" "$T/proj/n.ipynb" "$(list | tail -1)"
check "remind com 2 pendentes" '{"systemMessage":"ponytail: 2 arquivo(s) pendente(s) → /ponytail-session:trim"}' "$(run remind '{"session_id":"s1"}' | jq -c .)"
check "remind sem lista não imprime" "" "$(run remind '{"session_id":"outra"}')"
check "remind repetido com a mesma quantidade não imprime" "" "$(run remind '{"session_id":"s1"}')"
s2() { run track "$(edit Write "$T/proj/$1" file_path | jq -c '.session_id="s2"')"; }
s2 a.js; s2 b.js
check "outra sessão com a mesma quantidade tem marcador próprio" '{"systemMessage":"ponytail: 2 arquivo(s) pendente(s) → /ponytail-session:trim"}' "$(run remind '{"session_id":"s2"}' | jq -c .)"
s2 c.js
check "quantidade mudou: remind imprime de novo" '{"systemMessage":"ponytail: 3 arquivo(s) pendente(s) → /ponytail-session:trim"}' "$(run remind '{"session_id":"s2"}' | jq -c .)"
: >"$PONYTAIL_AUTO_DIR/s2" # como o trim esvazia a lista
check "lista esvaziada não imprime" "" "$(run remind '{"session_id":"s2"}')"
s2 a.js; s2 b.js
check "esvaziada e cresceu até a mesma quantidade: imprime de novo" '{"systemMessage":"ponytail: 2 arquivo(s) pendente(s) → /ponytail-session:trim"}' "$(run remind '{"session_id":"s2"}' | jq -c .)"

run track "$(edit Write "$T/proj/c.js" file_path)" # muda a quantidade: o silêncio abaixo tem de vir da flag, não do marcador
touch "$HOME/.claude/ponytail-auto.off"
run track "$(edit Write "$T/proj/b.js" file_path)"
check "Flag off: track não registra" "" "$(list | grep b.js)"
check "Flag off: remind não imprime" "" "$(run remind '{"session_id":"s1"}')"
rm "$HOME/.claude/ponytail-auto.off"

before=$(ls -A "$PONYTAIL_AUTO_DIR")
for mode in track remind; do
  out=$(run $mode 'isto não é json' 2>&1); code=$?
  check "JSON inválido em $mode: sai 0, sem saída" "0:" "$code:$out"
done
check "JSON inválido não cria arquivos" "$before" "$(ls -A "$PONYTAIL_AUTO_DIR")"

# --- Bash: sed/perl in place ---
rm -rf "$PONYTAIL_AUTO_DIR"
bashev() { jq -nc --arg c "$1" --arg d "$T/proj" '{session_id:"s1",cwd:$d,tool_name:"Bash",tool_input:{command:$c}}'; }
touch "$T"/proj/{x,y,z}.js "$T/proj/n.md" "$T/proj/s.sed" "$T/proj/com espaço.js"
bcase() { # nome comando arquivos-esperados...
  local name=$1 cmd=$2 want="" f; shift 2
  for f; do want+="${want:+$'\n'}$T/proj/$f"; done
  rm -rf "$PONYTAIL_AUTO_DIR"
  out=$(run track "$(bashev "$cmd")" 2>&1)
  check "$name" "$want|" "$(list)|$out"
}
bcase "sed -i relativo resolve pelo cwd" "sed -i 's/a/b/' x.js" x.js
bcase "-i.bak" "sed -i.bak 's/a/b/' x.js" x.js
bcase "-i''" "sed -i'' 's/a/b/' x.js" x.js
bcase "perl -pi -e" "perl -pi -e 's/a/b/' x.js" x.js
bcase "sed -Ei" "sed -Ei 's/a/b/' x.js" x.js
bcase "sed -ri" "sed -ri 's/a/b/' x.js" x.js
bcase "--in-place" "sed --in-place 's/a/b/' x.js" x.js
bcase "--in-place=.bak" "sed --in-place=.bak 's/a/b/' x.js" x.js
bcase "vários alvos, ./ e absoluto sem duplicar" "sed -i 's/a/b/' ./x.js y.js $T/proj/x.js" x.js y.js
bcase "nome com espaço" "sed -i 's/a/b/' 'com espaço.js'" "com espaço.js"
bcase "sed sem -i" "sed 's/a/b/' x.js"
bcase "perl sem -i" "perl -Mstrict -e 'print' x.js"
bcase "alvo inexistente, glob e variável" "sed -i 's/a/b/' nada.js *.js \$F"
bcase "filtros de exclusão valem" "sed -i 's/a/b/' n.md"
bcase "comando sem sed/perl" "grep -i foo x.js"
bcase "só o segmento do sed conta" "cat y.js && sed -i 's/a/b/' x.js; wc -l z.js" x.js
bcase "operador colado e redirecionamento" "sed -i 's/a/b/' x.js; cat y.js > z.js" x.js
bcase "script de -f não é alvo" "sed -i -f s.sed x.js" x.js
bcase "várias linhas" $'echo oi\nsed -i s/a/b/ x.js\ncat y.js' x.js
bcase "aspas sem par: descarta" "sed -i 's/a/b x.js"

# --- snapshot: baseline antes da primeira edição ---
rm -rf "$PONYTAIL_AUTO_DIR"
base="$PONYTAIL_AUTO_DIR/s1.base"
snap() { run snapshot "$(edit "${2:-Edit}" "$1" file_path)" 2>&1; }
echo antes >"$T/proj/e.js"
out=$(snap "$T/proj/e.js")
check "snapshot copia o arquivo, sem saída" "antes|" "$(cat "$base$T/proj/e.js" 2>/dev/null)|$out"
echo depois >"$T/proj/e.js"
snap "$T/proj/e.js"
check "snapshot não sobrescreve a cópia" "antes" "$(cat "$base$T/proj/e.js" 2>/dev/null)"

snap "$T/proj/novo.js" Write
echo criado >"$T/proj/novo.js"
snap "$T/proj/novo.js"
check "arquivo inexistente é marcado como novo uma vez só" "$T/proj/novo.js" "$(cat "$base.new" 2>/dev/null)"
check "arquivo novo não ganha cópia" "não" "$([ -e "$base$T/proj/novo.js" ] && echo sim || echo não)"

rm -rf "$PONYTAIL_AUTO_DIR"
echo a >"$T/proj/x.js"; echo b >"$T/proj/y.js"
run snapshot "$(bashev "sed -i 's/a/b/' x.js nada.js n.md; cat y.js")"
check "snapshot via sed -i copia só os alvos existentes" "$base$T/proj/x.js|" "$(find "$base" -type f)|$(cat "$base.new" 2>/dev/null)"
rm -rf "$PONYTAIL_AUTO_DIR"
run snapshot "$(bashev "perl -pi -e 's/a/b/' x.js")"
check "snapshot via perl -i copia o alvo" "$base$T/proj/x.js" "$(find "$base" -type f 2>/dev/null)"
rm -rf "$PONYTAIL_AUTO_DIR"
run snapshot "$(bashev "sed 's/a/b/' x.js")"
check "snapshot de Bash sem edição in place não cria nada" "" "$(ls -A "$PONYTAIL_AUTO_DIR" 2>/dev/null)"
for f in "$T/proj/README.md" "$T/proj/x.json" "$T/proj/c.yml" "$T/proj/composer.lock" "$T/proj/.env.local" "$T/proj/n.txt" "$HOME/.claude/x.js" "/tmp/x.js"; do
  snap "$f"
done
check "snapshot: caminhos filtrados não geram cópia nem marca" "" "$(ls -A "$PONYTAIL_AUTO_DIR" 2>/dev/null)"
touch "$HOME/.claude/ponytail-auto.off"
snap "$T/proj/x.js"; snap "$T/proj/outro.js"
rm "$HOME/.claude/ponytail-auto.off"
check "Flag off: snapshot não cria nada" "" "$(ls -A "$PONYTAIL_AUTO_DIR" 2>/dev/null)"
out=$(run snapshot 'isto não é json' 2>&1); code=$?
check "JSON inválido em snapshot: sai 0, sem saída nem arquivos" "0::" "$code:$out:$(ls -A "$PONYTAIL_AUTO_DIR" 2>/dev/null)"

hooks="$(dirname "$SCRIPT")/../hooks/hooks.json"
matcher() { jq -r --arg m "$2" ".hooks.$1[] | select(.hooks[].command | endswith(\$m)) | .matcher" "$hooks" 2>/dev/null; }
track_matcher=$(matcher PostToolUse track)
check "hooks.json: snapshot em PreToolUse com o matcher do track" "${track_matcher:-matcher do track ausente}" "$(matcher PreToolUse snapshot)"

exit $fail
