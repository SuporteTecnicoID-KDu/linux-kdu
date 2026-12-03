# KDu9 — Correção do GRUB (UUID errado) — patch de 1 clique

**Data:** 20/11/2026
**Público:** quem instalou o KDu9-Ion-Final em **modo manual** e caiu no `grub>`
ou em "error: no such device" / "unknown filesystem".

## O problema

No instalador em modo manual (particionamento próprio, ESP reaproveitada de
outra instalação), o `/etc/fstab`, o menu do GRUB e os atalhos `grub.cfg` da
partição EFI podem ficar apontando para o **UUID de outra máquina**. O
resultado é o clássico:

```
error: no such device: 4fd8e4fa-...
Entering rescue mode...  grub>
```

Não é defeito de hardware e não precisa reinstalar.

## A correção (1 clique)

Baixe e execute:

```bash
chmod +x KDu9-Patch-GRUB-UUID.sh
./KDu9-Patch-GRUB-UUID.sh
```

Ele toca **3 bipes**, pede a senha e, em seguida:

1. faz backup de tudo (menu, atalhos, ESP inteira, `fstab`, `efibootmgr`);
2. corrige o UUID da raiz e da ESP no `/etc/fstab` (aceita `UUID=`, `/dev/sdX`,
   `LABEL=` e `PARTUUID=`);
3. regenera o menu (`update-grub`) e valida a sintaxe;
4. regrava o GRUB na ESP (`--bootloader-id=KDu9`) e o fallback `EFI/BOOT`
   (`--removable`);
5. reescreve os `grub.cfg` da ESP com `search --no-floppy --fs-uuid` (sem o
   hint `hd0,gptN`, que quebra quando o disco muda de ordem);
6. coloca a entrada do KDu9 em 1º na NVRAM;
7. mostra o relatório final: ✅ consistente, ✅ com avisos, ⚠️ ainda há falhas.

Sem disco extra? Use o próprio live USB:

```bash
sudo bash /media/*/KDu9-Bkp/KDu9-Grub-Rescue.sh --repair --yes
```

## Ferramenta completa (opcional)

`KDu9-Grub-Rescue.sh` é o programa por trás do patch:

```bash
sudo ./KDu9-Grub-Rescue.sh            # painel gráfico (tema escuro)
sudo ./KDu9-Grub-Rescue.sh --diag     # 0=ok, 2=aviso, 3=falha
sudo ./KDu9-Grub-Rescue.sh --backup
sudo ./KDu9-Grub-Rescue.sh --restore  # volta um backup
sudo ./KDu9-Grub-Rescue.sh --selftest # confere comandos e pastas
```

No prompt `grub>` de emergência, o comando é:

```
insmod normal
normal
```

Se não subir, use a receita do guia (§5): `search --no-floppy --fs-uuid
--set=root <UUID>` e `configfile /boot/grub/grub.cfg`.

## Garantia

- **105** testes de função (árvore falsa, sem tocar no sistema).
- **24** verificações ponta a ponta em dois discos reais (ext4 + vfat em loop),
  no modo live com `chroot`, reproduzindo exatamente o defeito do instalador.
- Nada é apagado: só arquivos de boot são reescritos, sempre com backup antes.
- Log completo em `/var/log/kdu9-grub-rescue-<data>.log`.

## Arquivos

| Arquivo | Para que serve |
|---|---|
| `KDu9-Patch-GRUB-UUID.sh` | correção de 1 clique |
| `KDu9-Grub-Rescue.sh` | ferramenta completa (painel, diagnóstico, backup, restauração) |
| `GRUB-KDu9-Restauracao-2026-11-19.md` | guia completo, causa raiz e receita do `grub>` |
| `KDu9-GRUB-Auditoria-2026-11-20.md` | relatório da auditoria (16 defeitos corrigidos) |
| `testes/` | as duas baterias de teste |

**SuporteTecnicoID — www.indexdata.com.br**
