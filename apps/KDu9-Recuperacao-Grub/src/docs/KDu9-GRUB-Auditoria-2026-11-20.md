# KDu9 — Relatório de auditoria do Resgate do GRUB (20/11/2026)

**Objeto:** `KDu9-Grub-Rescue.sh` (KDu9-Ion-Final) — correção do bug de UUID do
instalador em **modo manual**, testada para liberação no SourceForge.

**Resultado:** aprovado. 105 testes de função + 24 verificações ponta a ponta
em discos reais (loop) passaram. Em máquina real, `--diag` retornou 0
(boot consistente).

---

## 1. Defeitos reais encontrados na auditoria (e corrigidos)

| # | Defeito | Efeito no mundo real | Correção |
|---|---|---|---|
| 1 | `fix_fstab` só reconhecia `UUID=` | `fstab` com `/dev/sda2` ou `LABEL=` continuava quebrado | aceita `UUID=`, `/dev/sdX`, `LABEL=`, `PARTUUID=` e preserva o resto da linha |
| 2 | `fix_fstab` não corrigia a linha da ESP | `/boot/efi` apontando para UUID morto | mesma regra para `/boot/efi`, inclusive no modo live (edita o fstab do sistema montado) |
| 3 | Atalho da ESP usava hint `hd0,gptN` | atalho quebra quando o disco muda de ordem | `search --no-floppy --fs-uuid --set=root <UUID>`, sem hint |
| 4 | Detecção podia eleger a própria mídia live | script "reparava" o pendrive | ignora partições com `casper/`, `live/`, `.disk`; exige `/etc/fstab` |
| 5 | `--root/--esp` só valiam no live | não dava para apontar partição no sistema instalado | honra `KDU9_ROOTDEV`/`KDU9_ESPDEV` nos dois modos |
| 6 | Raiz montada `ro` e depois gravada | reparo falhava em sistema real | `remount,rw` antes de escrever |
| 7 | Falhava com partição "já montada" | live com sistema montado à mão dava erro | reaproveita o ponto de montagem existente |
| 8 | `ensure_nvram` escolhia loader fixo | entrada quebrada se só existisse `grubx64.efi` | procura `shimx64` → `grubx64` → `BOOTX64.EFI`; falha se não houver nenhum |
| 9 | Auditoria de NVRAM montava caminho com `//` | entradas válidas do Windows apareciam como órfãs e podiam ser apagadas | normalização do caminho (`\EFI\...` → `/EFI/...`) |
| 10 | Verificador só entendia `search.fs_uuid` | acusava "UUID antigo" mesmo com atalho correto | `stub_uuid()` entende os dois formatos |
| 11 | FIFO de progresso abria só escrita | podia travar a tela de progresso | aberto com `<>` |
| 12 | `ui_menu` mostrava `—` com detalhe vazio; `ui_msg` pedia Enter | telas feias/travadas no modo texto | corrigidos; Enter só quando `-t 0` |
| 13 | Backup falho era reportado como sucesso | usuário achava que tinha backup | checa retorno de `do_backup` e avisa |
| 14 | `--dry-run` gravava fstab/stubs/backup | simulação alterava o sistema | dry-run não escreve em nenhum caminho |
| 15 | Backups em `/root` | gerenciador abria sem permissão | pasta do script, `chmod a+rX`, dono do usuário |
| 16 | `log` vazio quebrava redirecionamentos | erro `: Arquivo ou diretório inexistente` | `>>"${LOG:-/dev/null}"` |

## 2. Correções de usabilidade pedidas pelo dono

- Documentação abre na cópia local (guia `.md` na pasta do script).
- Telas escuras (tema `KDu9Royal`), com emojis ✅ ⚠️ ❌ ℹ️.
- Lista de backups mostra **só o nome**; cabeçalho "Abaixo segue lista de
  Backups existentes em: ..."; Dolphin abre com o tema real da sessão.
- **3 bips antes de qualquer pedido de senha** (`/opt/Scripts/KDu9-Sudo-Askpass.sh`),
  virou regra no `AGENTS.md`, `~/.bashrc` e `environment.d`.
- Patch de **um clique**: `KDu9-Patch-GRUB-UUID.sh` (+ atalho na Área de Trabalho).

## 3. Como foi testado

### 3.1 `testes/KDu9-Grub-Rescue-Testes.sh` — 105 verificações

Árvore falsa com raiz e ESP, `chroot`/`grub-install`/`update-grub`/
`grub-script-check`/`efibootmgr` simulados. Cobre: sintaxe, CLI, backup,
restauração, diagnóstico, `fix_fstab` (4 formatos), atalhos da ESP, NVRAM
(criar, não duplicar, órfã), reparo instalado, reparo live com chroot,
`--dry-run`, telas de texto e detecção por assinatura.

### 3.2 `testes/KDu9-Live-E2E.sh` — 24 verificações

Dois discos de verdade em loop (ext4 600 MB + vfat 64 MB) com o defeito do
instalador manual: UUID de outra máquina no `fstab`, no menu e nos dois
atalhos da ESP. Roda `--diag` (espera 3), `--repair --yes` em modo live com
`chroot` e confere: `update-grub`, `grub-install` (`--efi-directory`,
`--removable`), `fstab` (raiz e ESP), menu, atalhos sem hint, backup e
relatório final. `efibootmgr` falso: a NVRAM real nunca é tocada.

### 3.3 Máquina real

```
$ sudo KDu9-Grub-Rescue --diag
... 12 itens ✅ ... RESULTADO: boot consistente.
```

## 4. Limites conhecidos

- Secure Boot desligado; se ligar, usar `\EFI\KDu9\shimx64.efi`.
- GRUB legado (`i386-pc`) só quando existe partição `bios_grub`.
- Wayland/`pkexec`: o Resgate já se reescala sozinho; os 3 bips avisam.

## 5. Publicação (SourceForge)

1. Subir `KDu9-Patch-GRUB-UUID.sh` + `KDu9-Grub-Rescue.sh` + guia `.md`.
2. Anexar `testes/` (prova de funcionamento).
3. Texto do anúncio em `TEXTO-SourceForge-GRUB-2026-11-20.md`.

**Assinatura:** SuporteTecnicoID — www.indexdata.com.br
