#!/bin/bash
# ==========================================================================
# Projeto          : Linux KDu9-Ion-Final (Index Data)
# Script           : KDu9-Live-E2E — teste ponta a ponta do Resgate do GRUB
# Criado em        : 20/11/2026
# Identidade       : Royal Blue (#4169E1)
# --------------------------------------------------------------------------
# Monta DOIS DISCOS DE VERDADE (imagens ext4 + vfat em loop) com o mesmo
# defeito do instalador em modo manual (UUID morto no fstab, no grub.cfg e
# nos atalhos da ESP) e roda o KDu9-Grub-Rescue em MODO LIVE, com chroot.
#
# Não toca no disco da máquina: tudo acontece em imagens dentro de
# /var/tmp. O efibootmgr é substituído por um falso, para não mexer na NVRAM.
#
# Uso (precisa de root):
#   sudo ./KDu9-Live-E2E.sh
#
# Código de saída: 0 = passou, 1 = falhou.
# ==========================================================================
set -u

# acha o Resgate: variável, a cópia ao lado deste teste, ou o caminho oficial
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${KDU9_SCRIPT:-}"
if [ -z "$SCRIPT" ]; then
  for c in "$AQUI/KDu9-Grub-Rescue.sh" "$AQUI/../KDu9-Grub-Rescue.sh" /opt/Scripts/KDu9-Grub-Rescue; do
    [ -f "$c" ] && { SCRIPT="$c"; break; }
  done
fi
[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo: sudo $0" >&2; exit 1; }
[ -f "$SCRIPT" ] || { echo "Script não encontrado: $SCRIPT" >&2; exit 1; }
# arrastar arquivos para a VM pode perder o +x; usamos "bash $SCRIPT" em tudo
chmod +x "$SCRIPT" 2>/dev/null || true

W="/var/tmp/kdu9-e2e"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  \033[1;32m✅\033[0m %s\n' "$1"; }
no() {
  FAIL=$((FAIL + 1))
  printf '  \033[1;31m❌\033[0m %s\n' "$1"
  [ -n "${2:-}" ] && printf '      \033[38;5;244m%s\033[0m\n' "$2"
}
eq() { [ "$2" = "$3" ] && ok "$1" || no "$1" "esperado '$3' | obtido '$2'"; }
contem() { grep -qF -- "$3" "$2" 2>/dev/null && ok "$1" || no "$1" "'$3' não está em $2"; }
naocontem() { grep -qF -- "$3" "$2" 2>/dev/null && no "$1" "'$3' ainda está em $2" || ok "$1"; }

LIMPAR() {
  cd /
  for m in "$W/mnt/boot/efi" "$W/mnt"; do
    mountpoint -q "$m" 2>/dev/null && umount "$m" 2>/dev/null
  done
  [ -n "${L1:-}" ] && losetup -d "$L1" 2>/dev/null
  [ -n "${L2:-}" ] && losetup -d "$L2" 2>/dev/null
}
trap 'LIMPAR; [ "${KEEP:-0}" = 1 ] || rm -rf "$W"' EXIT

echo "════════════════════════════════════════════════════════════════════"
echo "  KDu9 • Resgate do GRUB — Teste ponta a ponta (modo LIVE)"
echo "  $(date '+%d/%m/%Y %H:%M:%S')"
echo "════════════════════════════════════════════════════════════════════"

rm -rf "$W"
mkdir -p "$W/mnt" "$W/bin" "$W/bkp" "$W/mnt/boot/efi"

# ------------------------------------------------------------- imagens -----
echo
echo "1. Criando dois discos de teste (ext4 + vfat)"
dd if=/dev/zero of="$W/root.img" bs=1M count=600 status=none
dd if=/dev/zero of="$W/esp.img" bs=1M count=64 status=none
mkfs.ext4 -q -F -L "Maq-Joao" "$W/root.img" || { echo "mkfs.ext4 falhou"; exit 1; }
mkfs.vfat -n BOOTEFI "$W/esp.img" >/dev/null || { echo "mkfs.vfat falhou"; exit 1; }
L1=$(losetup -f --show "$W/root.img") || exit 1
L2=$(losetup -f --show "$W/esp.img") || exit 1
echo "   raiz: $L1   ESP: $L2"

mount "$L1" "$W/mnt" || exit 1
mkdir -p "$W/mnt/boot/efi"          # o mkdir anterior ficou embaixo do ext4
mount "$L2" "$W/mnt/boot/efi" || exit 1

UUID_REAL=$(blkid -s UUID -o value "$L1")
UUID_ESP=$(blkid -s UUID -o value "$L2")
UUID_MORTO="DEAD-BEEF-0000-0000"

# ------------------------------------------------------- sistema falso -----
echo "2. Montando um KDu9 com os defeitos do instalador manual"
mkdir -p "$W/mnt"/{etc/default,boot/grub,usr/sbin,bin,usr/lib,lib/x86_64-linux-gnu,lib64,root}
printf 'PRETTY_NAME="KDu9-Ion-Final-Teste"\nID=kdu9\nVERSION_ID="0.1"\n' >"$W/mnt/etc/os-release"
printf 'maq-do-joao\n' >"$W/mnt/etc/hostname"
printf 'GRUB_DEFAULT=0\nGRUB_TIMEOUT=5\n' >"$W/mnt/etc/default/grub"
# o defeito: tudo apontando para o UUID de OUTRA máquina
printf 'UUID=%s  /  ext4  defaults  0  1\nUUID=%s  /boot/efi  vfat  umask=0077  0  1\n' \
  "$UUID_MORTO" "$UUID_MORTO" >"$W/mnt/etc/fstab"
printf 'menuentry "KDu9 (quebrado)" {\n  linux /boot/vmlinuz-7.0.0 root=UUID=%s ro quiet splash\n}\n' \
  "$UUID_MORTO" >"$W/mnt/boot/grub/grub.cfg"
: >"$W/mnt/boot/vmlinuz-7.0.0"
: >"$W/mnt/boot/initrd.img-7.0.0"

mkdir -p "$W/mnt/boot/efi/EFI/KDu9" "$W/mnt/boot/efi/EFI/BOOT"
printf 'search.fs_uuid %s root hd0,gpt2\nset prefix=($root)/boot/grub\nconfigfile $prefix/grub.cfg\n' \
  "$UUID_MORTO" >"$W/mnt/boot/efi/EFI/KDu9/grub.cfg"
printf 'search.fs_uuid %s root hd0,gpt2\nset prefix=($root)/boot/grub\nconfigfile $prefix/grub.cfg\n' \
  "$UUID_MORTO" >"$W/mnt/boot/efi/EFI/BOOT/grub.cfg"
printf 'MZshim' >"$W/mnt/boot/efi/EFI/KDu9/shimx64.efi"
printf 'MZgrub' >"$W/mnt/boot/efi/EFI/KDu9/grubx64.efi"
printf 'MZboot' >"$W/mnt/boot/efi/EFI/BOOT/BOOTX64.EFI"

# shell mínimo + stubs para o chroot conseguir executar
cp /bin/dash "$W/mnt/bin/sh" 2>/dev/null || cp /usr/bin/dash "$W/mnt/bin/sh"
for lib in $(ldd /bin/sh 2>/dev/null | awk '/=>/ {print $3}'); do
  mkdir -p "$W/mnt$(dirname "$lib")"
  cp "$lib" "$W/mnt$lib" 2>/dev/null
done
[ -e /lib64/ld-linux-x86-64.so.2 ] && {
  mkdir -p "$W/mnt/lib64"
  cp /lib64/ld-linux-x86-64.so.2 "$W/mnt/lib64/" 2>/dev/null
}
cat >"$W/mnt/usr/sbin/update-grub" <<EOS
#!/bin/sh
echo "update-grub \$*" >>/calls.log
{
  echo "menuentry 'KDu9 (teste)' {"
  echo "  linux /boot/vmlinuz-7.0.0 root=UUID=$UUID_REAL ro quiet splash"
  echo "  initrd /boot/initrd.img-7.0.0"
  echo "}"
} >/boot/grub/grub.cfg
exit 0
EOS
cat >"$W/mnt/usr/sbin/grub-install" <<'EOS'
#!/bin/sh
echo "grub-install $*" >>/calls.log
exit 0
EOS
cat >"$W/mnt/usr/sbin/grub-script-check" <<'EOS'
#!/bin/sh
echo "grub-script-check $*" >>/calls.log
exit 0
EOS
chmod +x "$W/mnt/usr/sbin/"*
printf '#!/bin/sh\necho "EFIBOOTMGR $*" >>/calls.log\nexit 0\n' >"$W/mnt/usr/sbin/efibootmgr"
chmod +x "$W/mnt/usr/sbin/efibootmgr"

# efibootmgr falso no host: a NVRAM da máquina NÃO pode ser tocada
cat >"$W/bin/efibootmgr" <<'EOS'
#!/bin/bash
echo "BootCurrent: 0000"
echo "BootOrder: 0000"
echo "Boot0000* Windows	HD(1,GPT,x)/File(\\EFI\\Microsoft\\Boot\\bootmgfw.efi)"
exit 0
EOS
chmod +x "$W/bin/efibootmgr"

sync
echo "   UUID real da raiz: $UUID_REAL   UUID da ESP: $UUID_ESP"

# o Resgate desmonta as partições ao sair: remontamos para inspecionar
montar() {
  mountpoint -q "$W/mnt" 2>/dev/null || mount "$L1" "$W/mnt" || return 1
  mountpoint -q "$W/mnt/boot/efi" 2>/dev/null || mount "$L2" "$W/mnt/boot/efi" || return 1
  return 0
}

# ------------------------------------------------------------ diagnóstico --
echo
echo "3. DIAGNÓSTICO no modo live (deve apontar falhas)"
SAIDA=$(KDU9_FORCE_LIVE=1 KDU9_UI=tty KDU9_BKPDIR="$W/bkp" \
  PATH="$W/bin:$PATH" bash "$SCRIPT" --diag --root "$L1" --esp "$L2" --tty --log "$W/log-diag.txt" 2>&1)
RC=$?
eq "diagnóstico retorna 3 (falhas)" "$RC" "3"
case "$SAIDA" in *"❌"*) ok "relatório mostra emoji de falha" ;; *) no "relatório mostra emoji de falha" ;; esac
case "$SAIDA" in *"UUID antigo"*) ok "detecta UUID antigo no menu/atalhos" ;; *) no "detecta UUID antigo no menu/atalhos" ;; esac
case "$SAIDA" in *"Existem falhas no boot"* | *"RESULTADO"*) ok "resume que há falhas" ;; *) no "resume que há falhas" ;; esac

# ---------------------------------------------------------------- reparo ---
echo
echo "4. REPARO no modo live (chroot, grub-install, atalhos, fstab)"
SAIDA=$(KDU9_FORCE_LIVE=1 KDU9_UI=tty KDU9_BKPDIR="$W/bkp" \
  PATH="$W/bin:$PATH" bash "$SCRIPT" --repair --yes --root "$L1" --esp "$L2" --log "$W/log-reparo.txt" 2>&1)
RC=$?
montar
case "$RC" in
0 | 2) ok "reparo terminou (rc=$RC)" ;;
*) no "reparo terminou (rc=$RC)" "$(printf '%s' "$SAIDA" | tail -3)"
     echo "      --- log do reparo ---"
     sed -n '1,40p' "$W/log-reparo.txt" 2>/dev/null | sed 's/^/      /' ;;
esac
case "$SAIDA" in *"Reparo concluído"*) ok "anunciou a conclusão do reparo" ;; *) no "anunciou a conclusão do reparo" ;; esac

contem "chroot rodou update-grub" "$W/mnt/calls.log" "update-grub"
contem "chroot rodou grub-install na ESP" "$W/mnt/calls.log" "--efi-directory=/boot/efi"
contem "chroot rodou o fallback --removable" "$W/mnt/calls.log" "--removable"
contem "fstab da raiz recebeu o UUID real" "$W/mnt/etc/fstab" "UUID=$UUID_REAL  /"
contem "fstab da ESP recebeu o UUID real" "$W/mnt/etc/fstab" "UUID=$UUID_ESP  /boot/efi"
naocontem "nenhum UUID morto sobrou no fstab" "$W/mnt/etc/fstab" "$UUID_MORTO"
contem "menu regenerado com o UUID real" "$W/mnt/boot/grub/grub.cfg" "$UUID_REAL"
naocontem "menu sem o UUID morto" "$W/mnt/boot/grub/grub.cfg" "$UUID_MORTO"
contem "atalho KDu9 corrigido" "$W/mnt/boot/efi/EFI/KDu9/grub.cfg" "$UUID_REAL"
contem "atalho BOOT corrigido" "$W/mnt/boot/efi/EFI/BOOT/grub.cfg" "$UUID_REAL"
naocontem "atalho sem hint de disco (hd0,gpt)" "$W/mnt/boot/efi/EFI/KDu9/grub.cfg" "hd0,gpt"
naocontem "nenhum atalho com UUID morto" "$W/mnt/boot/efi/EFI/BOOT/grub.cfg" "$UUID_MORTO"

[ -d "$W/bkp" ] && [ -n "$(ls -A "$W/bkp" 2>/dev/null)" ] && ok "criou backup antes de reparar" || no "criou backup antes de reparar"
contem "backup guardou o LEIA-ME" "$(ls -d "$W/bkp"/grub-rescue-*/LEIA-ME.txt 2>/dev/null | head -1)" "$UUID_REAL"

# ------------------------------------------------------- pós-reparo --------
echo
echo "5. DIAGNÓSTICO depois do reparo (deve estar consistente)"
SAIDA=$(KDU9_FORCE_LIVE=1 KDU9_UI=tty KDU9_BKPDIR="$W/bkp" \
  PATH="$W/bin:$PATH" bash "$SCRIPT" --diag --root "$L1" --esp "$L2" --tty --log "$W/log-diag2.txt" 2>&1)
RC=$?
case "$RC" in
0 | 2) ok "diagnóstico final sem falhas (rc=$RC)" ;;
*) no "diagnóstico final sem falhas (rc=$RC)" "$(printf '%s' "$SAIDA" | grep -E '❌|✖' | head -5)" ;;
esac
case "$SAIDA" in *"boot consistente"* | *"há avisos"*) ok "resultado final é consistente" ;; *) no "resultado final é consistente" ;; esac
naocontem "relatório final sem falha de UUID" "$W/mnt/etc/fstab" "$UUID_MORTO"

echo
echo "6. Autoteste da ferramenta"
bash "$SCRIPT" --selftest >/dev/null 2>&1
eq "autoteste sai 0" "$?" "0"

echo
echo "════════════════════════════════════════════════════════════════════"
TOTAL=$((PASS + FAIL))
if [ "$FAIL" -eq 0 ]; then
  printf '  \033[1;32m✅  %d/%d verificações passaram no teste ponta a ponta\033[0m\n' "$PASS" "$TOTAL"
  echo "════════════════════════════════════════════════════════════════════"
  exit 0
fi
printf '  \033[1;31m❌  %d falha(s) em %d verificações\033[0m\n' "$FAIL" "$TOTAL"
echo "════════════════════════════════════════════════════════════════════"
exit 1
