# Aplicativos KDu9

Ferramentas do projeto Linux KDu9 que rodam **fora da distro**, em qualquer
GNU/Linux com `bash` e `yad`. Cada pasta é um pacote completo: código,
instalador, desinstalador, tema, ícones e documentação.

| Aplicativo | Pasta | Para que serve |
|---|---|---|
| **KDu9 Agendar** | [`KDu9-Agendar/`](KDu9-Agendar/) | Agenda falada com relatório Royal Blue, marcação em lote e backups automáticos |
| **KDu9 Resgate do GRUB** | [`KDu9-Recuperacao-Grub/`](KDu9-Recuperacao-Grub/) | Diagnóstico, backup e reparo do GRUB, patch de UUID e auditoria da ESP |
| **KDu9 GitHub** | [`KDu9-GitHub/`](KDu9-GitHub/) | Painel gráfico para criar pastas, enviar arquivos e criar repositórios no GitHub |

## Instalação em 1 clique

1. Baixe o pacote em [Releases](../../releases) (`.tar.gz` ou `.zip`);
2. Extraia;
3. Dê **dois cliques** em `Instalar-KDu9-Agendar.desktop` ou
   `Instalar-KDu9-Resgate-GRUB.desktop`;
4. Confirme o aviso de confiança do KDE (só na primeira vez).

Nada é instalado como root: tudo vai para `~/.local/share/kdu9/`.
Para remover, use o `Desinstalar-*.desktop` da mesma pasta.

## Instalação pelo terminal

```bash
cd apps/KDu9-Agendar            # ou apps/KDu9-Recuperacao-Grub
bash instalar.sh                # instala no usuário
bash desinstalar.sh             # remove (mantém os dados)
bash desinstalar.sh --tudo      # remove também os dados/backups
```

## Versão e checksums

Cada app tem `VERSION`. Os pacotes publicados em Releases vêm acompanhados de
`SHA256SUMS` — confira com:

```bash
sha256sum -c SHA256SUMS
```

## Licença

GPL-3.0 (veja `LICENSE` dentro de cada app).
Projeto Linux KDu / Index Data — <https://www.indexdata.com.br>.
