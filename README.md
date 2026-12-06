# ponytail-session

Plugin do Claude Code que mostra o que a sessão editou e quem chama o que mudou, e passa o [ponytail](https://github.com/DietrichGebert/ponytail) só sobre esses arquivos.

Projeto independente: não é afiliado ao autor do `ponytail`.

## Instalação

Requer `bash`, `jq` e `python3` (Linux ou WSL); o plugin `ponytail` só é exigido pelo `trim`.

```
/plugin marketplace add gustavorah/ponytail-session
/plugin install ponytail-session@ponytail-session
```

Para atualizar: `/plugin marketplace update ponytail-session` e depois `/plugin update ponytail-session@ponytail-session`.

## Uso

Os hooks registram os arquivos de código editados, guardam uma cópia de cada um antes da primeira edição (o passe revisa só o que a sessão mudou) e lembram no fim do turno quando a quantidade de pendências muda. Rode:

```
/ponytail-session:trim
```

O comando revisa com `ponytail:ponytail-review`, aplica os cortes sem pedir confirmação (só em arquivos da lista) e termina com o link de uma página HTML local: antes e depois lado a lado, o motivo de cada corte e quem chama a função alterada. Nada é publicado nem aberto sozinho.

Para só ver o que a sessão alterou e quem chama cada função alterada, sem cortar nada nem precisar do `ponytail`:

```
/ponytail-session:impact
```

É só leitura (não mexe na lista, no baseline nem no resultado do `trim`), segue um nível de chamadores e termina com o link de uma página HTML local no mesmo formato, com o selo "alterado".

- Edições via Bash só são vistas com `sed -i` e `perl -i`.
- Para pausar os hooks: `touch ~/.claude/ponytail-auto.off`.

## Testes

```
bash tests/ponytail-auto.test.sh
bash tests/ponytail-view.test.sh
```

## Licença

MIT. Veja `LICENSE`.
