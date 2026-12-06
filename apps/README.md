# Aplicativos KDu9

Os aplicativos do KDu9 agora ficam em **repositórios próprios** no perfil:

- [kdu9-agendar](https://github.com/SuporteTecnicoID-KDu/kdu9-agendar) — Agenda falada, relatório Royal Blue, marcação em lote e backups automáticos
- [kdu9-github](https://github.com/SuporteTecnicoID-KDu/kdu9-github) — Painel gráfico para criar pastas, enviar arquivos e criar repositórios no GitHub
- [KDu9-Fallback](https://github.com/SuporteTecnicoID-KDu/KDu9-Fallback) — Fallback automático de modelos para OpenCode quando há limite/quota (429)
- [KDu9-GRUB-Rescue](https://github.com/SuporteTecnicoID-KDu/KDu9-GRUB-Rescue) — Diagnóstico, backup e reparo do GRUB, patch de UUID e auditoria da ESP

Este diretório (`apps/`) no repositório `linux-kdu` é mantido apenas como índice/ponteiro.

## Versão e checksums

Cada app tem `VERSION`. Os pacotes publicados em Releases vêm acompanhados de
`SHA256SUMS` — confira com:

```bash
sha256sum -c SHA256SUMS
```

## Licença

GPL-3.0 (veja `LICENSE` dentro de cada app).
Projeto Linux KDu / Index Data — <https://www.indexdata.com.br>.
