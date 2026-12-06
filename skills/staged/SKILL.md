---
name: staged
description: Mostre o que está no stage do git e quem chama cada função alterada.
disable-model-invocation: true
---

# staged

Só leitura: não adiciona nem tira nada do stage, não edita arquivos e não mexe na lista nem no baseline da sessão. Não depende dos hooks. Compara o `HEAD` (antes) com o stage (depois, o que vai para o commit, não o disco). Alterações fora do stage ficam de fora. Abaixo, `$P` = `${IMPACT_DIR:-/tmp/impact}/${CLAUDE_SESSION_ID}`.

Faça tudo na sessão principal, sem subagentes.

1. **Escopo:** vá para a raiz do repositório (`cd "$(git rev-parse --show-toplevel)"`; o `git grep` do passo 2 só procura abaixo do diretório atual) e rode `git diff --cached --no-renames --name-only`. Fora de um repositório git, diga isso e pare. Sem nenhum arquivo, diga que o stage está vazio e pare. Arquivo novo: antes vazio; apagado: depois vazio; renomeado aparece como apagado + novo. Para ver o que mudou: `git diff --cached --no-renames -- <arquivo>`.

2. **Registrar cada alteração** em `$P.staged.json`, uma por função, método, constante ou export alterado (alteração fora disso não ganha entrada: o arquivo aparece só com o diff). Use caminhos absolutos em `file`.
   - Procure chamadores no stage: `git grep --cached -n -F -w '<nome>'`, no máximo 10 ocorrências, ignorando a própria definição. shortcut: grep por nome pega homônimos; descarte os que claramente não são chamadas. Só um nível: não siga quem chama o chamador.
   - Leia o trecho de cada chamador no stage (`git show :<caminho>`), nunca do disco, para as linhas baterem com o commit. Anote o método que contém a chamada e o que a alteração significa para ele.
   - `reason` diz o que mudou na função.
   - `line` (opcional): a primeira linha alterada da função no stage (a que aparece no diff); a página usa para ligar o cartão ao diff. Omita se não souber.
   ```json
   {"cuts": [
     {"file": "/abs/a.js", "function": "soma", "line": 12, "reason": "agora retorna direto, sem variável temporária",
      "callers": [{"method": "total", "file": "/abs/b.js", "line": 42, "impact": "continua igual: só a implementação interna mudou"}]}
   ]}
   ```

3. **Gerar a visualização**, na raiz do repositório: `python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/impact-view.py" --staged "${CLAUDE_SESSION_ID}"`. Imprime o link `file://` e o caminho do HTML; não abra o HTML. Se não imprimir nada, o stage não tem alterações: diga isso, sem link.

4. **Resumir:** por função alterada, uma linha com os chamadores e o impacto em cada um (ou "sem chamadores"); por último o link e o caminho do HTML impressos no passo 3.
