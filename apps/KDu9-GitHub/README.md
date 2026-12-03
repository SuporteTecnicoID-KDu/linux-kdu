# KDu9 GitHub — painel gráfico

Painel em YAD para organizar o GitHub sem decorar comandos:

- ver e abrir seus repositórios;
- **criar pasta** dentro de um repositório;
- **enviar um ou vários arquivos** para uma pasta;
- **criar repositório** novo;
- ver o conteúdo de uma pasta.

## Token

Por padrão o token **não é gravado no disco**: fica só na memória e vale
até fechar o painel. Isso evita que ele vá junto com clones da máquina.

- Quem quiser guardar precisa marcar a caixa *“Guardar neste computador”*
  (vai para `~/.config/kdu9/github.token`, permissão 600).
- Alternativa sem arquivo: `export KDU9_GITHUB_TOKEN=...` antes de abrir.

Escopos: `repo` (token clássico) ou `Contents: Read and write`
(fine-grained). Crie em <https://github.com/settings/tokens>.

## Requisitos

`bash`, `yad`, `curl`, `jq`.

## Uso

```bash
./kdu9-github.sh          # ou o atalho KDu9 — GitHub
```
