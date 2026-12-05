# ponytail-session

Plugin do Claude Code que passa o [ponytail](https://github.com/DietrichGebert/ponytail) só sobre os arquivos que a sessão editou.

## Instalação

Requer o plugin `ponytail` instalado, além de `bash`, `jq` e `python3` (Linux ou WSL).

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

- Edições via Bash só são vistas com `sed -i` e `perl -i`.
- Para pausar os hooks: `touch ~/.claude/ponytail-auto.off`.

## Testes

```
bash tests/ponytail-auto.test.sh
bash tests/ponytail-view.test.sh
```
