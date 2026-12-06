---
name: impact
description: Mostre o que esta sessão alterou e quem chama cada função alterada, sem cortar nada.
disable-model-invocation: true
---

# impact

Só leitura: não edita arquivos, não esvazia a lista nem apaga o baseline, e não precisa do plugin `ponytail`. Lista da sessão: `/tmp/ponytail-auto/${CLAUDE_SESSION_ID}`, um caminho absoluto por linha, gravada por um hook. Abaixo, `$P` = `/tmp/ponytail-auto/${CLAUDE_SESSION_ID}`.

Faça tudo na sessão principal, sem subagentes.

1. **Ler a lista** e descartar os caminhos que não existem mais. Se a lista não existir ou não sobrar nenhum arquivo, diga que não há alterações e pare. Use apenas a lista deste ID.

2. **Escopo de cada arquivo** pelo baseline: caminho em `$P.base.new` (criado pela sessão) é o arquivo inteiro; com cópia em `$P.base<caminho>`, o escopo é a saída de `diff -u "$P.base<caminho>" <caminho>` (sem saída, sem alteração); sem cópia nem marca, o arquivo inteiro.

3. **Registrar cada alteração** em `$P.impact.json`, uma por função, método, constante ou export alterado (alteração fora disso não ganha entrada: o arquivo aparece só com o diff):
   - Rode `grep -rn -F -w '<nome>'` na raiz do projeto do arquivo (`git grep -n -F -w` se for git), no máximo 10 ocorrências, ignorando a própria definição. shortcut: grep por nome pega homônimos; descarte os que claramente não são chamadas. Só um nível: não siga quem chama o chamador.
   - Para cada chamada real, abra o trecho e anote o método que a contém e o que a alteração significa para ele.
   - `reason` diz o que mudou na função. Não use `skipped`.
   - `line` (opcional): a primeira linha alterada da função no arquivo atual (a que aparece no diff); a página usa para ligar o cartão ao diff. Omita se não souber.
   ```json
   {"cuts": [
     {"file": "/abs/a.js", "function": "soma", "line": 12, "reason": "agora retorna direto, sem variável temporária",
      "callers": [{"method": "total", "file": "/abs/b.js", "line": 42, "impact": "continua igual: só a implementação interna mudou"}]}
   ]}
   ```

4. **Gerar a visualização:** `python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/ponytail-view.py" "${CLAUDE_SESSION_ID}" impact`. Imprime o link `file://` e o caminho do HTML; não abra o HTML. Se não imprimir nada, nenhum arquivo difere do baseline: diga que não há alterações, sem link.

5. **Resumir:** por função alterada, uma linha com os chamadores e o impacto em cada um (ou "sem chamadores"); por último o link e o caminho do HTML impressos no passo 4.
