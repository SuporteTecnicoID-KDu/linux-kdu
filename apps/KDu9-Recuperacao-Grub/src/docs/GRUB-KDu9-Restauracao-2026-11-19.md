# KDu9 — Correção do GRUB (19/11/2026) e guia de restauração

> Documento de recuperação de conhecimento.
> Se o sistema voltar a cair no prompt `grub>`, siga a seção **“Conserto rápido (receita)”**.
> Se for reinstalar tudo do zero, siga **“Procedimento completo a partir do live USB”**.

---

## 1. Ambiente no momento da correção

| Item | Valor |
|---|---|
| Distro | `KDu9-Ion-Final-Rv4-IA-Voz` (base KDE neon / Ubuntu 24.04 “noble”) |
| Kernel | `7.1.2-070102-generic` |
| GRUB | `2.12-1ubuntu7.3` |
| Firmware | UEFI (com suporte a boot legado/CSM) |
| Secure Boot | **desativado** |
| Usuário instalado | `KDu9-Recepcao` (uid 1000) |
| Usuário do live | `KDu9-Labo` |

### Discos e partições (`/dev/sda` = SSD LITEON CV8-8E256-HP, GPT)

| Partição | Tamanho | FS | Rótulo | UUID | Função |
|---|---|---|---|---|---|
| sda1 | 7 MB | — | — | PARTUUID `e897d356-ce10-4789-ab6a-2248ece3a8a3` | `bios_grub` (GRUB modo legado) |
| sda2 | 286 MB | vfat | `BOOTEFI` | `F5CA-9DAB` | ESP (EFI System Partition) |
| sda3 | 111,5 GB | ext4 | `KDu9-Recepcao` | `85f15456-3c0b-4e38-82bd-261e9a60a567` | **raiz do sistema instalado** |
| sda4 | 121,1 GB | ext4 | `KDu9-Bkp` | `91b05a57-b6b9-4db4-904d-e074d143c1af` | dados/backup (este documento está aqui) |
| sda5 | 5,6 GB | swap | — | `35c82dee-86f5-47ed-9661-ac8600ddaa86` | swap (não consta no `/etc/fstab`) |

- Disco GPT ID: `40CE23C3-D3B1-4EF3-944B-4C912A8F4758`
- ESP = PARTUUID `9375d227-420a-4070-b7a6-0a297cd01e6b` (usada nas entradas de boot)
- Pendrive de instalação: `/dev/sdb` (Ventoy, `KDu9Pd-Gpt`)

> **IMPORTANTE:** o UUID que importa é **`85f15456-3c0b-4e38-82bd-261e9a60a567`** (`sda3`).
> Se esse UUID mudar (reinstalação/format), **todos** os `grub.cfg` da ESP precisam ser regravados.

---

## 2. Sintoma

Ao ligar o notebook e escolher o **disco interno** no boot do firmware (ou a entrada “EFI Hard Drive”), o GRUB **não mostra o menu** e cai no prompt:

```
grub>
```

O sistema em si estava íntegro: kernel, initrd e `/boot/grub/grub.cfg` corretos em `sda3`.

---

## 3. Causa raiz (diagnóstico)

O problema **não** estava no `grub.cfg` do sistema, e por isso o **Grub Customizer não resolvia**.

O primeiro estágio gravado na ESP estava apontando para instalações antigas que não existem mais:

| Arquivo na ESP | UUID que procurava | Situação |
|---|---|---|
| `EFI/BOOT/grub.cfg` (fallback do disco) | `0c4fc051-22fc-404d-8a3e-411509bfd448` | **morto** → caía no `grub>` |
| `EFI/kde/grub.cfg` | `3c73fa22-8c8a-4230-bb9d-b34768aad448` | morto |
| `EFI/kdu9-ion-final/grub.cfg` | `d206108c-00d6-4151-a0b1-5f15a4407c23` | morto |
| `EFI/KDu9/grub.cfg` | `85f15456-…` | correto |
| `EFI/kdu9-ion-final-rv4-ia-voz/grub.cfg` | `85f15456-…` | correto |

### Por que cai no prompt

Cada `grub.cfg` da ESP tem este formato:

```
search.fs_uuid <UUID> root hd0,gpt3
set prefix=($root)'/boot/grub'
configfile $prefix/grub.cfg
```

Se o `search.fs_uuid` não encontra o UUID, `root` fica vazio; o `set prefix=($root)...` falha e o GRUB aborta para o prompt `grub>`.
Confirmado: **nenhum** dos três UUIDs antigos existia mais (`blkid -U` não retornava nada).

### Ordem de boot do firmware (antes)

`BootOrder: 2001, 0002, 3002, 0003, 0006, 0004, 0001, 2002, 2004`

- `0002` = “KDE neon” → `\EFI\kde\shimx64.efi` → UUID morto
- `0006` = “EFI Hard Drive” → fallback `\EFI\BOOT\BOOTX64.EFI` → UUID morto

Ou seja: as duas opções mais prováveis de “boot pelo disco” estavam quebradas.

### Detalhe importante sobre o Grub Customizer

O Grub Customizer “proxifica” os scripts em `/etc/grub.d`:

```
/etc/grub.d/10_linux_proxy
/etc/grub.d/21_linux_proxy
/etc/grub.d/proxifiedScripts/linux
/etc/grub.d/bin/grubcfg_proxy
/etc/grub.d/.script_sources.txt
```

Ele **só** gera `/boot/grub/grub.cfg`. Ele **não** regrava `grubx64.efi`/`shimx64.efi` nem os `grub.cfg` da ESP.
Portanto: **sempre que reinstalar ou trocar o disco, rode `grub-install`** (seção 5), não apenas o Grub Customizer/`update-grub`.

Observação: `10_linux_proxy` **e** `21_linux_proxy` executam o mesmo `proxifiedScripts/linux` (o segundo só remove entradas e redefine `gfxmode`). O resultado final gerado estava correto (1 entrada principal + submenu “Advanced options” + memtest). Não é a causa do problema.

---

## 4. O que foi feito (comandos exatos)

### 4.1 Montar o sistema instalado a partir do live

```bash
sudo mkdir -p /mnt/sys
sudo mount /dev/sda3 /mnt/sys
sudo mount /dev/sda2 /mnt/sys/boot/efi
for d in dev proc sys run; do sudo mount --bind /$d /mnt/sys/$d; done

# CRÍTICO: bind de /sys NÃO traz o efivarfs (submount).
# Sem isto o grub-install avisa "EFI variables cannot be set on this system".
sudo mount --bind /sys/firmware/efi/efivars /mnt/sys/sys/firmware/efi/efivars
```

### 4.2 Backup (feito antes de qualquer alteração)

```bash
TS=$(date +%Y%m%d-%H%M%S)
D=/mnt/sys/root/grub-backup-$TS
sudo mkdir -p $D
sudo cp -a /mnt/sys/boot/grub/grub.cfg        $D/grub.cfg
sudo cp -a /mnt/sys/boot/efi/EFI/BOOT/grub.cfg $D/EFI-BOOT-grub.cfg
sudo cp -a /mnt/sys/boot/efi/EFI/KDu9/grub.cfg $D/EFI-KDu9-grub.cfg
sudo sh -c "efibootmgr -v > $D/efibootmgr.txt"
```

Backup criado nesta data: **`/root/grub-backup-20261119-065524/`** (no sistema instalado, `sda3`).

### 4.3 Regenerar o menu do sistema

```bash
sudo chroot /mnt/sys /usr/sbin/update-grub
sudo chroot /mnt/sys grub-script-check /boot/grub/grub.cfg   # valida a sintaxe
```

### 4.4 Regravar o GRUB na ESP (UEFI) e no MBR (legado)

```bash
# Entrada principal (\EFI\KDu9) + NVRAM
sudo chroot /mnt/sys grub-install \
  --target=x86_64-efi --efi-directory=/boot/efi \
  --bootloader-id=KDu9 --recheck

# Fallback \EFI\BOOT (usado por "EFI Hard Drive" / quando não há entrada NVRAM)
sudo chroot /mnt/sys grub-install \
  --target=x86_64-efi --efi-directory=/boot/efi \
  --removable --recheck

# Modo legado (MBR + partição bios_grub sda1)
sudo chroot /mnt/sys grub-install --target=i386-pc /dev/sda --recheck
```

### 4.5 Corrigir todos os `grub.cfg` da ESP

Conteúdo aplicado em **todos** os diretórios (`BOOT`, `kde`, `KDu9`, `kdu9-ion-final`, `kdu9-ion-final-rv4-ia-voz`):

```
search.fs_uuid 85f15456-3c0b-4e38-82bd-261e9a60a567 root hd0,gpt3 
set prefix=($root)'/boot/grub'
configfile $prefix/grub.cfg
```

> Repetir em `kde` e `kdu9-ion-final` foi proposital: são restos de instalações antigas e ficavam apontando para UUIDs mortos. Como os UUIDs antigos não existem mais em nenhum dispositivo, é seguro reapontá-los.

### 4.6 Limpar a NVRAM (entradas de boot do firmware)

```bash
sudo efibootmgr -b 0002 -B     # KDE neon (UUID morto)
sudo efibootmgr -b 0003 -B     # duplicada de \EFI\KDu9
sudo efibootmgr -b 0005 -B     # kdu9-ion-final (UUID morto)
sudo efibootmgr -o 0007,0006,0001,0004,2001,3002
```

Resultado final:

```
BootOrder: 0007,0006,0001,0004,2001,3002
Boot0006* EFI Hard Drive (LITEON CV8-8E256-HP)   -> fallback \EFI\BOOT
Boot0007* KDu9-Ion-Final-Rv4-IA-Voz              -> \EFI\KDu9\shimx64.efi
Boot0001* Notebook Hard Drive (legado/MBR)
Boot2001* EFI USB Device
Boot3002* Internal Hard Disk or Solid State Disk
```

### 4.7 Conferências feitas

- `grub-script-check /boot/grub/grub.cfg` → sintaxe OK
- `/boot/grub/grub.cfg` contém **somente** o UUID `85f15456-…` (22 ocorrências)
- Entradas do menu: principal, submenu Advanced (normal + recovery), memtest x64 e UEFI Firmware Settings
- `vmlinuz`, `initrd`, fonte `/usr/share/grub/unicode.pf2` e imagem de fundo `/opt/Scripts/Progs/Icones/Grub-SSD.png` existem
- Todos os `grub.cfg` da ESP com `search.fs_uuid 85f15456-…`
- MBR com código do GRUB; `bios_grub` regravado; ESP com 265 MB livres

---

## 5. Conserto rápido (receita) — se voltar a cair em `grub>`

> **Atalho:** o script **`KDu9-Grub-Rescue`** (seção 11) executa automaticamente
> tudo o que está descrito nesta seção — inclusive o backup e as conferências.
> Use a receita abaixo quando estiver sem o script ou quiser fazer à mão.

### 5.1 Boot manual imediato pelo prompt do GRUB (sem pendrive)

No prompt `grub>` digite (uma linha por vez):

```
insmod part_gpt
insmod ext2
search --no-floppy --fs-uuid --set=root 85f15456-3c0b-4e38-82bd-261e9a60a567
configfile /boot/grub/grub.cfg
```

Se o `configfile` não funcionar, inicialize direto:

```
linux /boot/vmlinuz-7.1.2-070102-generic root=UUID=85f15456-3c0b-4e38-82bd-261e9a60a567 ro quiet splash
initrd /boot/initrd.img-7.1.2-070102-generic
boot
```

### 5.2 Conserto definitivo (live USB)

```bash
# 1) identificar as partições (NÃO confie nos números; confira pelo rótulo/UUID)
lsblk -f

# 2) montar (ajuste se a raiz não for sda3; ESP é a partição vfat BOOTEFI)
sudo mkdir -p /mnt/sys
sudo mount /dev/sda3 /mnt/sys
sudo mount /dev/sda2 /mnt/sys/boot/efi
for d in dev proc sys run; do sudo mount --bind /$d /mnt/sys/$d; done
sudo mount --bind /sys/firmware/efi/efivars /mnt/sys/sys/firmware/efi/efivars

# 3) regenerar e reinstalar
sudo chroot /mnt/sys update-grub
sudo chroot /mnt/sys grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=KDu9 --recheck
sudo chroot /mnt/sys grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --recheck
sudo chroot /mnt/sys grub-install --target=i386-pc /dev/sda --recheck

# 4) conferir NVRAM
sudo efibootmgr -v
#    se necessário, criar entrada e pôr em primeiro:
#    sudo efibootmgr -c -d /dev/sda -p 2 -L "KDu9-Ion-Final-Rv4-IA-Voz" -l '\EFI\KDu9\shimx64.efi'
#    sudo efibootmgr -o 0007,0006,0001,0004,2001,3002

# 5) desmontar
sudo umount /mnt/sys/sys/firmware/efi/efivars
for d in run sys proc dev; do sudo umount /mnt/sys/$d; done
sudo umount /mnt/sys/boot/efi
sudo umount /mnt/sys
```

> `grub-install --removable` é o que conserta o caso “escolho o disco no boot do firmware”.
> `--bootloader-id=KDu9` é o que cria a entrada nomeada no menu de boot (F9/F10/Esc, varia por fabricante).

### 5.3 Verificação rápida

```bash
# todos devem mostrar o MESMO UUID da raiz
for d in /mnt/sys/boot/efi/EFI/*/; do printf '%-50s ' "$(basename $d)"; grep -o 'search.fs_uuid [^ ]*' "$d/grub.cfg"; done

# deve bater com a raiz
blkid -s UUID -o value /dev/sda3

# entradas do menu
grep -E '^menuentry|^submenu' /mnt/sys/boot/grub/grub.cfg
```

---

## 6. Procedimento completo a partir do live USB (reinstalação do zero)

Só é necessário se o UUID da raiz mudar ou se a ESP for recriada.

1. Boot no pendrive Ventoy e abrir terminal.
2. `lsblk -f` e confirmar: raiz = ext4 `KDu9-Recepcao`, ESP = vfat `BOOTEFI`.
3. Montar tudo (bloco 5.2, passo 2), **incluindo o bind do efivarfs**.
4. `update-grub` + os três `grub-install` (bloco 5.2, passo 3).
5. Conferir/limpar NVRAM (bloco 5.2, passo 4).
6. Regravar os `grub.cfg` da ESP se algum tiver ficado com UUID antigo (bloco 4.5).
7. Desmontar e reiniciar.

### Se o UUID da raiz mudar

Substituir `85f15456-3c0b-4e38-82bd-261e9a60a567` pelo novo UUID em:
- `/etc/fstab` (linha da raiz)
- todos os `grub.cfg` da ESP (bloco 4.5)

O `/boot/grub/grub.cfg` é regerado pelo `update-grub`, não precisa editar à mão.

---

## 7. Arquivos e caminhos que importam

| Caminho | Papel |
|---|---|
| `/boot/grub/grub.cfg` | menu real (gerado por `update-grub`; permissão `-rw------- root`) |
| `/boot/grub/x86_64-efi/` | módulos GRUB UEFI (281 arquivos) |
| `/boot/grub/i386-pc/` | módulos GRUB legado (289 arquivos) |
| `/boot/vmlinuz-7.1.2-070102-generic` | kernel |
| `/boot/initrd.img-7.1.2-070102-generic` | initramfs |
| `/boot/efi/EFI/KDu9/` | entrada principal UEFI (`shimx64.efi` + `grubx64.efi` + `grub.cfg`) |
| `/boot/efi/EFI/BOOT/` | fallback (`BOOTX64.EFI` + `grub.cfg`) |
| `/etc/default/grub` | `GRUB_TIMEOUT=2`, `GRUB_DISTRIBUTOR`, tema/fundo |
| `/etc/grub.d/` | scripts (proxificados pelo Grub Customizer) |
| `/root/grub-backup-20261119-065524/` | backup feito antes da correção |

### Configuração visual atual (`/etc/default/grub`)

```
GRUB_DEFAULT="0"
GRUB_TIMEOUT_STYLE="menu"
GRUB_TIMEOUT="2"
GRUB_DISTRIBUTOR="KDu9-Ion-Final-Rv4-IA-Voz"
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash loglevel=3"
GRUB_BACKGROUND="/opt/Scripts/Progs/Icones/Grub-SSD.png"
GRUB_GFXMODE="auto"
GRUB_DISABLE_OS_PROBER="true"
```

---

## 8. Restaurar o backup (se algo piorar)

```bash
sudo mount /dev/sda3 /mnt/sys
sudo mount /dev/sda2 /mnt/sys/boot/efi
sudo cp -a /mnt/sys/root/grub-backup-20261119-065524/grub.cfg /mnt/sys/boot/grub/grub.cfg
sudo cp -a /mnt/sys/root/grub-backup-20261119-065524/EFI-BOOT-grub.cfg /mnt/sys/boot/efi/EFI/BOOT/grub.cfg
```

Depois, se preciso, repetir `grub-install` (bloco 4.4).

---

## 9. Pendências / observações

1. **Swap não está no `/etc/fstab`.** A `sda5` (UUID `35c82dee-86f5-47ed-9661-ac8600ddaa86`) existe e funciona, mas o sistema instalado não a ativa. Para ativar:
   ```bash
   echo 'UUID=35c82dee-86f5-47ed-9661-ac8600ddaa86  none  swap  sw  0  0' | sudo tee -a /etc/fstab
   sudo swapon -a
   ```
2. **Pastas `EFI/kde` e `EFI/kdu9-ion-final`** são restos de instalações antigas. Não têm mais entrada de firmware e foram reapontadas para o sistema atual. Podem ser removidas se quiser limpar (~6 MB), mas não atrapalham.
3. **Secure Boot está desativado.** O fallback `EFI/BOOT` foi gravado sem assinatura (`grub-install --removable`). Se um dia ativar Secure Boot, use `\EFI\KDu9\shimx64.efi` (assinado, pacote `grub-efi-amd64-signed`) ou regrave o fallback com a variante assinada.
4. **Sudo do live:** em `/etc/sudoers.d/casper` a regra está para `kdu9labo` (minúsculo) e o usuário do live é `KDu9-Labo` — por isso o `sudo` pedia senha no live. Não afeta o sistema instalado.
5. **Não use apenas o Grub Customizer** após reinstalar. Ele só edita `/boot/grub/grub.cfg`; o primeiro estágio da ESP precisa de `grub-install`.
6. Kernel atual: **7.1.2-070102-generic**. Ao instalar kernel novo, `update-grub` atualiza o menu, mas **não** precisa regravar a ESP.

---

## 10. Checklist de 30 segundos (quando suspeitar do GRUB)

```bash
lsblk -f | grep -E 'sda|BOOTEFI'          # partições/UUIDs
sudo efibootmgr -v                        # entradas e ordem
sudo mount /dev/sda3 /mnt && sudo mount /dev/sda2 /mnt/boot/efi
grep -o 'search.fs_uuid [^ ]*' /mnt/boot/efi/EFI/*/grub.cfg
blkid -s UUID -o value /dev/sda3
grep -E '^menuentry|^submenu' /mnt/boot/grub/grub.cfg
sudo umount /mnt/boot/efi /mnt
```

Se todos os `search.fs_uuid` == UUID da raiz e existem `menuentry`s → o GRUB está consistente; o problema é firmware/ordem de boot.
Se algum `search.fs_uuid` está diferente → refazer seção 4.4/4.5.

---

## 11. Script de resgate automático — `KDu9-Grub-Rescue`

Criado em 19/11/2026 para transformar toda a seção 4 em um clique (ou um comando),
com backup automático antes de qualquer alteração.

### 11.1 Onde está

| Cópia | Caminho | Para que serve |
|---|---|---|
| Programa | `/opt/Scripts/KDu9-Grub-Rescue` | uso normal, dentro do sistema |
| Reserva | `KDu9-Bkp/KDu9-Grub-Rescue.sh` | usar a partir do live USB (sobrevive a reinstalação) |
| Atalho | menu de aplicativos → **KDu9 — Resgate do GRUB** | abre o painel gráfico |
| Atalho | `~/Desktop/KDu9-Resgate-do-GRUB.desktop` | ícone na Área de Trabalho |
| Leia-me | `KDu9-Bkp/LEIA-ME-RESGATE-GRUB.txt` | instruções de emergência, 1 página |
| Instalador | `Projeto Padrão/instalar.sh` | reinstala tudo (após formatar, por exemplo) |
| Patch 1 clique | `KDu9-Patch-GRUB-UUID.sh` | conserta o boot sem abrir o painel (seção 11.8) |
| Testes | `testes/KDu9-Grub-Rescue-Testes.sh` (105) e `testes/KDu9-Live-E2E.sh` (24) | provam cada função e o fluxo live real (seção 11.9) |

### 11.2 Como usar

```bash
sudo KDu9-Grub-Rescue            # painel gráfico (ou menu de texto sem X)
sudo KDu9-Grub-Rescue --diag     # só diagnóstico  (0=ok 2=aviso 3=falha)
sudo KDu9-Grub-Rescue --backup   # só backup
sudo KDu9-Grub-Rescue --repair   # conserta (pede confirmação)
sudo KDu9-Grub-Rescue --manual   # receita para o prompt grub>
sudo KDu9-Grub-Rescue --cleanup  # remove entradas órfãs da NVRAM
```

Do live USB, sem instalar nada:

```bash
sudo bash /media/*/KDu9-Bkp/KDu9-Grub-Rescue.sh --repair
```

Opções: `--dry-run` (mostra sem executar), `--yes` (não pergunta),
`--root /dev/sdX` e `--esp /dev/sdX` (forçar partições), `--log ARQUIVO`.

### 11.3 O que o reparo faz (na ordem)

1. Backup completo (menu, atalhos da ESP, ESP inteira em `.tar.gz`, `efibootmgr`, `fstab`, log).
2. Confere/corrige o UUID da raiz e da ESP no `/etc/fstab`.
3. `update-grub` + `grub-script-check` (valida a sintaxe).
4. `grub-install --target=x86_64-efi --bootloader-id=KDu9 --recheck`.
5. `grub-install --target=x86_64-efi --removable --recheck` (fallback `EFI/BOOT`).
6. `grub-install --target=i386-pc` **somente** se existir partição `bios_grub`.
7. Reescreve todos os `grub.cfg` da ESP com o UUID atual.
8. Garante a entrada na NVRAM e a coloca em 1º na ordem de boot.
9. Relatório final com ✔/▲/✖ por item.

No modo live ele faz as montagens da seção 4.1, **incluindo o bind do efivarfs**,
e roda tudo dentro de `chroot`.

### 11.4 Segurança

- **Sempre** cria backup antes (local e espelhado na partição `KDu9-Bkp`).
- `--dry-run` mostra os comandos sem executar.
- Só mexe no GRUB: não toca em dados, não formata, não apaga partições.
- A remoção de entradas da NVRAM é opcional e mostra o que vai apagar antes.
- Log completo em `/var/log/kdu9-grub-rescue-<data>.log`.

### 11.5 Restaurar um backup

Painel → **Mais opções** → **Restaurar**. Ele lista os backups (locais e na
partição `KDu9-Bkp`), copia os arquivos antigos e, em seguida, regrava o GRUB.

### 11.6 Se o UUID da raiz mudar

Nada a fazer à mão: o script detecta o UUID real de `sda3` na próxima execução
e reescreve todos os atalhos e o `fstab` (se necessário).

### 11.7 Pedido de senha com 3 bips

O dono às vezes está longe da tela. Toda vez que a ferramenta precisa de senha
de administrador ela **toca 3 bips** e só então abre a janela:

- script: `/opt/Scripts/KDu9-Sudo-Askpass.sh` (usado como `SUDO_ASKPASS`);
- já configurado no `~/.bashrc` e em `~/.config/environment.d/60-kdu9-askpass.conf`;
- o próprio Resgate do GRUB também bipa antes de escalar por `pkexec`/`sudo`;
- para desligar num caso específico: `KDU9_SEM_BIP=1`.

### 11.8 Patch de um clique — `KDu9-Patch-GRUB-UUID.sh`

Para quem só quer consertar o boot e não abrir o painel:

```bash
./KDu9-Patch-GRUB-UUID.sh            # repara (3 bips + senha)
./KDu9-Patch-GRUB-UUID.sh --diag     # só diagnostica
./KDu9-Patch-GRUB-UUID.sh --backup   # só faz backup
```

Ele acha o `KDu9-Grub-Rescue.sh` na própria pasta (ou em `/opt/Scripts`),
abre no Konsole quando é chamado por duplo clique, chama `--repair --yes`
e termina dizendo em uma linha o que aconteceu: ✅ consistente, ✅ com
avisos, ⚠️ ainda há falhas, ❌ não terminou.

### 11.9 Como os testes foram feitos (20/11/2026)

`testes/KDu9-Grub-Rescue-Testes.sh` — 105 verificações sem tocar no sistema:
monta uma árvore falsa (raiz + ESP + `chroot`, `grub-install`, `update-grub`,
`grub-script-check` e `efibootmgr` de mentira) e exercita `do_backup`,
`do_repair`, `do_restore`, `fix_fstab` (com `UUID=`, `/dev/sdX`, `LABEL=` e
`PARTUUID=`), `fix_stubs`, `ensure_nvram`, `cleanup_nvram`, `--dry-run`,
telas, CLI e detecção.

`testes/KDu9-Live-E2E.sh` — 24 verificações com **discos de verdade**: cria
uma imagem ext4 (raiz) e uma vfat (ESP) em loop, instala o defeito do
instalador manual (UUID de outra máquina no `fstab`, no menu e nos atalhos) e
roda o Resgate em modo live com `chroot`, conferindo `fstab`, menu, atalhos,
fallback `EFI/BOOT` e backup. O `efibootmgr` é falso: a NVRAM real não é
tocada. Precisa de root (`sudo ./KDu9-Live-E2E.sh`) e tudo é apagado no fim.

Resultado final: **105/105** e **24/24**. Em máquina real, `--diag` saiu com
0 (boot consistente) antes e depois da auditoria.

### 11.10 Limitações conhecidas

- Precisa de `yad` para o modo gráfico (já vem no KDu9). Sem X, cai no menu de texto.
- O modo gráfico é executado como root via `pkexec` (o KDE pede a senha).
- Secure Boot continua desativado; se for ativado, use `\EFI\KDu9\shimx64.efi`
  (assinado) — o fallback `--removable` não é assinado.
- Auditado e testado em 20/11/2026: 105 testes de função + 24 verificações
  ponta a ponta em dois discos de verdade (ext4 + vfat em loop), no modo live
  com `chroot`. Ver seção 11.9.
- No live ele reaproveita partições que já estejam montadas (Dolphin, execução
  anterior) em vez de falhar com "já montado", e remonta a raiz em `rw` para
  gravar — antes ele podia tentar escrever em montagem somente leitura.

---

## 12. Continuidade — onde ficou o resto (19/11/2026)

O que aconteceu neste equipamento virou um **kit de correção** para o Master,
em `KDu9-Bkp/KDu9-GRUB-Kit-2026-11-19/`:

| Arquivo | Conteúdo |
|---|---|
| `00-LEIA-PRIMEIRO.md` | por onde começar e a regra de ouro (auditar antes de corrigir) |
| `KDu9-GRUB-Dossie-2026-11-19.md` | causa raiz provada, os 4 defeitos do instalador, plano completo |
| `KDu9-Install-v3.8.5-TRECHOS.sh` | blocos A–E prontos para o instalador |
| `KDu9-LuO-GRUB-TRECHO.sh` | bloco pronto para o `LuOup` (conserta máquinas já instaladas) |
| `KDu9-Grub-Audit` | auditoria enxuta: `--fix` corrige; sem `--fix` só lê |
| `KDu9-Grub-Rescue.sh` | cópia da ferramenta completa desta seção 11 |

Resumo da causa (detalhada no dossiê): a ESP desta máquina foi **reaproveitada**
de instalações anteriores; três dos sete atalhos apontavam para UUIDs mortos, e
a ordem de boot da NVRAM escolhia um deles. O instalador v3.8.4 não formata a
ESP no modo manual, não cria o `EFI/BOOT/grub.cfg` e não grava a NVRAM no
chroot (falta o `efivarfs`). Daí o defeito só aparecer em máquina real
reinstalada — nunca em VM de disco virgem.
