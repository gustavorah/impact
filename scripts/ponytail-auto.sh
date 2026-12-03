#!/usr/bin/env bash
# Hooks do passe ponytail. snapshot: copia o arquivo antes da primeira edição. track: registra arquivos editados. remind: lembra no fim do turno quando a quantidade de pendentes muda.
[ -e "$HOME/.claude/ponytail-auto.off" ] && exit 0
dir=${PONYTAIL_AUTO_DIR:-/tmp/ponytail-auto}
in=$(cat)
# Roda em todo comando Bash: sai antes do jq se não houver sed/perl in place.
if [[ $in == *'"tool_name":"Bash"'* ]]; then
  [[ $in =~ (sed|perl) && $in =~ [[:space:]]-([a-zA-Z0-9]*i|-in-place) ]] || exit 0
fi
sid=$(jq -er '.session_id' 2>/dev/null <<<"$in") || exit 0
list="$dir/$sid"
mode=$1

record() {
  case $1 in
    "") return ;;
    *.md|*.json|*.yaml|*.yml|*.lock|*.txt|*/.env*|"$HOME"/.claude/*|/tmp/*) return ;;
  esac
  mkdir -p "$dir"
  if [[ $mode == snapshot ]]; then baseline "$1"; else add_line "$1" "$list"; fi
}

add_line() { grep -qxF "$1" "$2" 2>/dev/null || echo "$1" >>"$2"; }

# Estado do arquivo antes da primeira edição da sessão: cópia, ou marca de "novo".
baseline() {
  [ -e "$list.base$1" ] && return
  grep -qxF "$1" "$list.base.new" 2>/dev/null && return
  if [ -e "$1" ]; then
    mkdir -p "$list.base" && cp --parents "$1" "$list.base/"
  else
    add_line "$1" "$list.base.new"
  fi
}

# Heurística: só os argumentos de um segmento sed/perl in place que são arquivos existentes.
# shortcut: via Bash só sed -i/perl -i são vistos; ampliar se edições por >, tee, mv ou scripts passarem a escapar do passe.
scan() { # tokens de um segmento
  local t f skip=
  [[ $1 == sed || $1 == perl ]] || return
  shift
  [[ " $* " =~ \ (-[nErszplaw0]*i|--in-place) ]] || return
  for t; do
    [[ $skip ]] && { skip=; continue; }
    case $t in
      -f) skip=1 ;;
      -*|"") ;;
      *)
        [[ $t == /* ]] && f=$t || f=$cwd/$t
        [ -f "$f" ] && record "$(realpath -s "$f")"
        ;;
    esac
  done
}

scan_command() {
  local line tokens t end seg
  while IFS= read -r line; do
    # xargs respeita as aspas; com aspas sem par ele falha e a linha é descartada.
    tokens=$(xargs -n1 printf '%s\n' 2>/dev/null <<<"$line") || continue
    seg=()
    while IFS= read -r t; do
      end=
      [[ $t == *\; ]] && { t=${t%;}; end=1; }
      case $t in
        '&&'|'||'|'|'|'&'|[\<\>]*|[0-9]\>*) end=1 t= ;;
      esac
      [[ $t ]] && seg+=("$t")
      [[ $end ]] && { scan "${seg[@]}"; seg=(); }
    done <<<"$tokens"
    scan "${seg[@]}"
  done
}

case $mode in
  track|snapshot)
    if [[ $(jq -r '.tool_name' <<<"$in") == Bash ]]; then
      cwd=$(jq -r '.cwd' <<<"$in")
      scan_command <<<"$(jq -r '.tool_input.command // empty' <<<"$in")"
    else
      record "$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$in")"
    fi
    ;;
  remind)
    n=$(wc -l 2>/dev/null <"$list") || exit 0
    # Repetir o mesmo número todo turno vira ruído; lista vazia grava 0 para o próximo crescimento avisar de novo.
    [ "$n" == "$(cat "$list.reminded" 2>/dev/null)" ] && exit 0
    if [ "$n" -gt 0 ]; then jq -nc --arg m "ponytail: $n arquivo(s) pendente(s) → /ponytail-session:trim" '{systemMessage: $m}' || exit 0; fi
    echo "$n" >"$list.reminded"
    ;;
esac
exit 0
