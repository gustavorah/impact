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

## Testes

```
bash tests/impact-hooks.test.sh
bash tests/impact-view.test.sh
```

## Licença

MIT. Veja `LICENSE`.
