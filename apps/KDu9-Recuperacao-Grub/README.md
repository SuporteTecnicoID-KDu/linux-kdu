# KDu9 — Resgate do GRUB

**Diagnóstico, backup e reparo do GRUB em um clique — feito para o GNU/Linux KDu9.**

Reúne o painel gráfico de resgate, o patch de UUID e a auditoria da ESP num
pacote autocontido, com tema Royal Blue, documentação e testes.

## O que resolve

- Sistema que cai no prompt `grub>` ou não encontra o menu de boot;
- GRUB apontando para o **UUID de outra máquina** (bug de instalação manual/clonagem);
- Atalhos da ESP e `fstab` inconsistentes;
- Necessidade de **backup antes de mexer** e restauração depois;
- Diagnóstico somente-leitura para saber o que está errado antes de reparar.

## Conteúdo do pacote

| Arquivo | Para que serve |
|---|---|
| `KDu9-Grub-Rescue.sh` | Painel principal: diagnóstico, backup, reparo e restauração |
| `KDu9-Patch-GRUB-UUID.sh` | Correção de 1 clique para UUID errado |
| `KDu9-Grub-Audit` | Auditoria leve da ESP/NVRAM (`--fix`, `--clean`) |
| `KDu9-Sudo-Askpass.sh` | Pede a senha com 3 bipes antes de abrir a janela |
| `themes/KDu9Royal/` | Tema escuro Royal Blue usado nas telas |
| `docs/` | Guia de restauração, auditoria e texto para o SourceForge |
| `testes/` | Testes automatizados e roteiro live E2E |

## Requisitos

- GNU/Linux com `bash`, `yad`, `util-linux`, `grub2-common`, `efibootmgr`;
- Acesso de administrador (`sudo`) para reparar;
- Para máquinas UEFI: ESP montada ou detectável (o script monta sozinho).

No Debian/Ubuntu/KDu9:

```bash
sudo apt install yad efibootmgr grub2-common
```

## Instalação — 1 clique

1. Extraia o pacote (`kdu9-recuperacao-grub-1.1.0.tar.gz` ou `.zip`);
2. Clique **uma vez** em **`Instalar-KDu9-Resgate-GRUB.desktop`**;
3. Confirme o aviso de confiança do KDE (só na primeira vez);
4. Pronto: **KDu9 — Resgate do GRUB** e **KDu9 — Corrigir o GRUB (1 clique)**
   aparecem no desktop, no menu e no terminal (`kdu9-grub-rescue`).

Para remover: **`Desinstalar-KDu9-Resgate-GRUB.desktop`**.

## Instalação pelo terminal

```bash
cd kdu9-recuperacao-grub
bash instalar.sh
```

Instala sem root em:

```
~/.local/share/kdu9/KDu9-Recuperacao-Grub/
├── KDu9-Grub-Rescue.sh
├── KDu9-Patch-GRUB-UUID.sh
├── KDu9-Grub-Audit
├── KDu9-Sudo-Askpass.sh
├── backups/
├── docs/
├── icones/
├── testes/
└── themes/KDu9Royal/
```

Para outro local:

```bash
KDU9_PREFIX=/opt/kdu9 bash instalar.sh
```

## Uso rápido

```bash
# diagnóstico (não altera nada)
KDu9-Grub-Rescue.sh --diag

# backup
KDu9-Grub-Rescue.sh --backup

# reparo com confirmação
sudo KDu9-Grub-Rescue.sh --repair

# reparo sem perguntar (live USB / automação)
sudo KDu9-Grub-Rescue.sh --repair --yes

# simular sem alterar
KDu9-Grub-Rescue.sh --dry-run
```

Ou use os ícones: o painel gráfico mostra o estado, explica cada opção e guarda
um backup antes de qualquer alteração.

## Segurança

- **Sempre faz backup antes** de regravar o GRUB; os backups ficam em
  `backups/` com data e hora;
- `--dry-run` mostra o que faria, sem tocar em nada;
- A auditoria só move pastas antigas para `<ESP>/kdu9-old-efi/` — nunca apaga;
- Leia o guia em `docs/GRUB-KDu9-Restauracao-2026-11-19.md` antes de reparar
  uma máquina que não é sua.

## Documentação

- [`docs/GRUB-KDu9-Restauracao-2026-11-19.md`](src/docs/GRUB-KDu9-Restauracao-2026-11-19.md) — guia completo;
- [`docs/KDu9-GRUB-Auditoria-2026-11-20.md`](src/docs/KDu9-GRUB-Auditoria-2026-11-20.md) — auditoria;
- [`docs/TEXTO-SourceForge-GRUB-2026-11-20.md`](src/docs/TEXTO-SourceForge-GRUB-2026-11-20.md) — texto de divulgação.

## Licença

GPL-3.0 — veja [LICENSE](LICENSE).

Projeto Linux KDu / Index Data — <https://www.indexdata.com.br>.
