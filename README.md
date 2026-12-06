# impact

Plugin do Claude Code que mostra o que a sessão alterou e quem chama cada função alterada, com o antes e o depois lado a lado numa página HTML local.

## Instalação

Requer `bash`, `jq` e `python3` (Linux ou WSL).

```
/plugin marketplace add gustavorah/impact
/plugin install impact@impact
```

Para atualizar: `/plugin marketplace update impact` e depois `/plugin update impact@impact`.

## Uso

Os hooks registram os arquivos de código editados na sessão, guardam uma cópia de cada um antes da primeira edição e lembram no fim do turno quando a quantidade de arquivos alterados muda. Rode:

```
/impact:session
```

O comando é só leitura: compara cada arquivo com a cópia de antes da primeira edição da sessão, procura quem chama cada função alterada (um nível) e diz o que a mudança significa para cada chamador. Termina com um resumo e o link de uma página HTML local, com o diff lado a lado e um cartão por função alterada. Nada é publicado nem aberto sozinho.

- O escopo é tudo o que mudou desde o início da sessão.
- Edições via Bash só são vistas com `sed -i` e `perl -i`.
- Para pausar os hooks: `touch ~/.claude/impact.off`.

### `/impact:staged`

```
/impact:staged
```

Mostra o que está no stage do git (`git add`) e quem chama cada função alterada, no mesmo formato de página e resumo do `/impact:session`. Não depende dos hooks e funciona sobre alterações feitas à mão.

- O "antes" é o arquivo no `HEAD`; o "depois" e os trechos dos chamadores vêm do stage, não do disco. Alterações fora do stage ficam de fora.
- Arquivo novo tem antes vazio, apagado tem depois vazio, renomeado aparece como apagado + novo e binário aparece como "binário, sem diff".
- Fora de um repositório git, ou com o stage vazio, o comando avisa e para.
- É só leitura: não mexe no stage, nos arquivos nem no estado da sessão.

## Testes

```
bash tests/impact-hooks.test.sh
bash tests/impact-view.test.sh
```

## Licença

MIT. Veja `LICENSE`.
