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

exit $fail
