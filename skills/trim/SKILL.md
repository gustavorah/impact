---
name: trim
description: Passe ponytail sobre os arquivos modificados nesta sessão.
disable-model-invocation: true
---

# trim

Lista da sessão: `/tmp/ponytail-auto/${CLAUDE_SESSION_ID}`, um caminho absoluto por linha, gravada por um hook. Abaixo, `$P` = `/tmp/ponytail-auto/${CLAUDE_SESSION_ID}`.

Faça todo o passe na sessão principal, sem subagentes.

**Antes de tudo:** se a skill `ponytail:ponytail-review` não estiver disponível, responda "instale o plugin ponytail" e pare, sem tocar em nenhum arquivo.

1. **Ler a lista** e descartar os caminhos que não existem mais. Se a lista não existir ou não sobrar nenhum arquivo, diga que não há nada pendente e pare. Use apenas a lista deste ID.

2. **Definir o escopo de cada arquivo** pelo baseline da sessão (o estado de antes da primeira edição), dentro ou fora do git:
   - caminho listado em `$P.base.new` (criado pela sessão): o escopo é o arquivo inteiro;
   - com cópia em `$P.base<caminho>`: o escopo é a saída de `diff -u "$P.base<caminho>" <caminho>`; sem saída, o arquivo não tem o que revisar;
   - sem cópia nem marca: o escopo é o arquivo inteiro.

3. **Revisar:** chame a skill `ponytail:ponytail-review` sobre esses escopos.

4. **Snapshot do "antes"**, apagando o do passe anterior: `rm -rf "$P.before" "$P.cuts.json" "$P.html" && mkdir -p "$P.before" && cp --parents <arquivos da lista> "$P.before/"`

5. **Aplicar** os achados direto, sem pedir confirmação: invocar `/ponytail-session:trim` já é a autorização. Edite somente arquivos da lista. Um corte que exigiria alterar outro arquivo (por exemplo, quem chama uma função removida) é pulado. O comportamento do código deve continuar o mesmo.

6. **Registrar cada corte** (aplicado ou pulado) em `$P.cuts.json`:
   - Para a função/método alterado, rode `grep -rn -w '<nome>'` na raiz do projeto do arquivo (`git grep -n -w` se for git), no máximo 10 ocorrências, ignorando a própria definição. shortcut: grep por nome pega homônimos; descarte os que claramente não são chamadas dessa função.
   - Para cada chamada real, abra o trecho e anote o método que a contém e o que o corte significa para ele.
   - Formato:
     ```json
     {"cuts": [
       {"file": "/abs/a.js", "function": "soma", "line": 12, "reason": "variável temporária inútil", "skipped": false,
        "callers": [{"method": "total", "file": "/abs/b.js", "line": 42, "impact": "continua igual: só a implementação interna mudou"}]}
     ]}
     ```
   - `line` (opcional): a primeira linha alterada da função no arquivo **depois** do passe (a que aparece no diff); a página usa para ligar o cartão ao diff. Omita se não souber.
   - Corte pulado: `"skipped": true`, `reason` diz por quê, e o chamador que impediu o corte vai em `callers`.

7. **Verificar:** se o projeto dos arquivos tiver um comando óbvio de teste ou lint (AGENTS.md, package.json, composer.json, Makefile), rode e, se um corte quebrou algo, conserte ou desfaça o corte (e tire-o do manifesto). Sem comando óbvio, o resumo diz que nada foi verificado.

8. **Gerar a visualização:** `python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/ponytail-view.py" "${CLAUDE_SESSION_ID}"`. Imprime o link `file://` e o caminho do HTML; sem nenhum corte, não imprime nada e não gera arquivo. Não abra o HTML.

9. **Esvaziar a lista e apagar o baseline**, depois da última edição (as edições do passe também passam pelos hooks): `: > "$P" && rm -rf "$P.base" "$P.base.new"`. As próximas edições são comparadas com o estado pós-passe. O snapshot (`$P.before`), o manifesto e o HTML ficam até o próximo `/ponytail-session:trim`.

10. **Resumir:**
    - por arquivo, uma linha para cada corte com o que foi cortado, marcada `[auto-aplicado]` (`skipped` falso ou ausente) ou `[pulado]` (`skipped: true`); para arquivo sem corte, diga que não havia o que cortar;
    - na linha de cada corte `[pulado]`, o motivo;
    - o resultado da verificação, em uma linha;
    - por último, o link e o caminho do HTML impressos no passo 8 (ou "nenhum corte, sem visualização").
