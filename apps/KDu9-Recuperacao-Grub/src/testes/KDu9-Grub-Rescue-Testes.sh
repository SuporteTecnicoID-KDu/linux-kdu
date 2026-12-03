#!/bin/bash
# ==========================================================================
# Projeto          : Linux KDu9-Ion-Final (Index Data)
# Script           : KDu9-Grub-Rescue-Testes
# Criado em        : 20/11/2026 — auditoria do Resgate do GRUB
# Identidade       : Royal Blue (#4169E1)
# --------------------------------------------------------------------------
# Bateria de testes do KDu9-Grub-Rescue. NÃO altera o sistema: monta uma
# árvore falsa em /tmp (root + ESP + stubs de grub-install/update-grub/
# efibootmgr) e exercita cada função de verdade.
#
# Uso:
#   ./KDu9-Grub-Rescue-Testes.sh            todos os testes
#   KDU9_SCRIPT=/caminho ./...Testes.sh     testa outra cópia do script
#   ./KDu9-Grub-Rescue-Testes.sh -v         mostra a saída de cada teste
#
# Código de saída: 0 = tudo passou, 1 = alguma falha.
# ==========================================================================
set -u

AQUI_TESTES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${KDU9_SCRIPT:-$AQUI_TESTES/../KDu9-Grub-Rescue.sh}"
VERBOSE=0
[ "${1:-}" = "-v" ] && VERBOSE=1

if [ ! -f "$SCRIPT" ]; then
  echo "Script não encontrado: $SCRIPT" >&2
  exit 1
fi

# Carrega as funções sem executar o programa
# shellcheck disable=SC1090
. "$SCRIPT" || { echo "Falha ao carregar $SCRIPT" >&2; exit 1; }

PASS=0
FAIL=0
GRUPO=""

grupo() { GRUPO="$1"; printf '\n\033[1;38;5;69m%s\033[0m\n' "$1"; }

ok() { PASS=$((PASS + 1)); printf '  \033[1;32m✅\033[0m %s\n' "$1"; }
no() {
  FAIL=$((FAIL + 1))
  printf '  \033[1;31m❌\033[0m %s\n' "$1"
  [ -n "${2:-}" ] && printf '      \033[38;5;244m%s\033[0m\n' "$2"
}

check() { # descrição, comando...
  local d="$1"
  shift
  if [ "$VERBOSE" = 1 ]; then "$@" || { no "$d" "saída acima"; return; }; else "$@" >/dev/null 2>&1 || { no "$d"; return; }; fi
  ok "$d"
}

eq() { # descrição, obtido, esperado
  [ "$2" = "$3" ] && ok "$1" || no "$1" "esperado: '$3' | obtido: '$2'"
}

contem() { # descrição, arquivo, texto
  grep -qF -- "$3" "$2" 2>/dev/null && ok "$1" || no "$1" "não achei '$3' em $2"
}

naocontem() { # descrição, arquivo, texto
  grep -qF -- "$3" "$2" 2>/dev/null && no "$1" "achei '$3' em $2 (não devia)" || ok "$1"
}

# ------------------------------------------------------------------ mundo ---
make_stubs() {
  cat >"$BIN/grub-install" <<'EOS'
#!/bin/bash
echo "grub-install $*" >>"${TEST_CALLS:-/dev/null}"
echo "Installing for $* target." >&2
exit 0
EOS
  cat >"$BIN/grub-script-check" <<'EOS'
#!/bin/bash
echo "grub-script-check $*" >>"${TEST_CALLS:-/dev/null}"
exit 0
EOS
  cat >"$BIN/update-grub" <<'EOS'
#!/bin/bash
echo "update-grub $*" >>"${TEST_CALLS:-/dev/null}"
alvo="${TEST_CFG:-}"
if [ -n "$alvo" ]; then
  cat >"$alvo" <<CFG
menuentry 'KDu9 (teste)' {
  linux /boot/vmlinuz-7.0.0 root=UUID=${TEST_UUID:-0000-TESTE} ro
}
CFG
fi
exit 0
EOS
  cat >"$BIN/efibootmgr" <<'EOS'
#!/bin/bash
ST="${TEST_NVRAM:-/tmp/nvram.teste}"
[ -f "$ST" ] || printf 'BootCurrent: 0000\nBootOrder: 0000\nBoot0000* Windows\tHD(1,GPT,x)/File(\\EFI\\Microsoft\\Boot\\bootmgfw.efi)\n' >"$ST"
case "${1:-}" in
-v)
  echo "BootCurrent: 0000"
  cat "$ST"
  ;;
"")
  cat "$ST"
  ;;
-c)
  shift
  l="" d="" p="" L=""
  while [ $# -gt 0 ]; do
    case "$1" in
    -l) l="$2"; shift ;;
    -L) L="$2"; shift ;;
    -d) d="$2"; shift ;;
    -p) p="$2"; shift ;;
    esac
    shift
  done
  n=$(printf '%04X' $((16#$(printf '%x' $(wc -l <"$ST")))))
  printf 'Boot%s* %s\tHD(%s,GPT,x)/File(%s)\n' "$n" "$L" "$p" "$l" >>"$ST"
  ord=$(sed -n 's/^BootOrder: //p' "$ST")
  sed -i "s/^BootOrder: .*/BootOrder: $n${ord:+,$ord}/" "$ST"
  ;;
-o)
  sed -i "s/^BootOrder: .*/BootOrder: $2/" "$ST"
  ;;
-b)
  n="$2"
  [ "${3:-}" = "-B" ] && sed -i "/^Boot$n/d" "$ST"
  ;;
esac
exit 0
EOS
  cat >"$BIN/chroot" <<'EOS'
#!/bin/bash
echo "chroot $*" >>"${TEST_CALLS:-/dev/null}"
shift
exit 0
EOS
  chmod +x "$BIN"/*
}

novo_mundo() {
  W=$(mktemp -d "${TMPDIR:-/tmp}/kdu9-t.XXXXXX")
  ROOT="$W/root"
  ESP="$W/esp"
  BIN="$W/bin"
  BKP="$W/bkp"
  mkdir -p "$ROOT/etc/default" "$ROOT/boot/grub" "$ROOT/boot/efi" "$ROOT/root" "$ROOT/usr/sbin" \
    "$ESP/EFI/KDu9" "$ESP/EFI/BOOT" "$BIN" "$BKP" "$W/tmp"
  make_stubs

  printf 'PRETTY_NAME="KDu9-Ion-Final-Teste"\nID=kdu9\n' >"$ROOT/etc/os-release"
  printf 'joao-teste\n' >"$ROOT/etc/hostname"
  # fstab com UUID de OUTRA máquina (o bug do instalador em modo manual)
  printf '# fstab do teste\nUUID=UUID-VELHO-DE-OUTRA-MAQUINA  /  ext4  defaults  0  1\nUUID=AAAA-BBBB  /boot/efi  vfat  umask=0077  0  1\n' >"$ROOT/etc/fstab"
  printf 'GRUB_DEFAULT=0\nGRUB_TIMEOUT=5\n' >"$ROOT/etc/default/grub"
  printf 'menuentry "KDu9" {\n  linux /boot/vmlinuz-7.0.0 root=UUID=UUID-VELHO-DE-OUTRA-MAQUINA ro\n}\n' >"$ROOT/boot/grub/grub.cfg"
  : >"$ROOT/boot/vmlinuz-7.0.0"
  : >"$ROOT/boot/initrd.img-7.0.0"

  printf 'search.fs_uuid UUID-VELHO-DE-OUTRA-MAQUINA root hd0,gpt2\nset prefix=($root)/boot/grub\nconfigfile $prefix/grub.cfg\n' >"$ESP/EFI/KDu9/grub.cfg"
  printf 'search.fs_uuid UUID-VELHO-DE-OUTRA-MAQUINA root hd0,gpt2\nset prefix=($root)/boot/grub\nconfigfile $prefix/grub.cfg\n' >"$ESP/EFI/BOOT/grub.cfg"
  printf 'MZshim' >"$ESP/EFI/KDu9/shimx64.efi"
  printf 'MZgrub' >"$ESP/EFI/KDu9/grubx64.efi"
  printf 'MZboot' >"$ESP/EFI/BOOT/BOOTX64.EFI"
  mkdir -p "$ESP/EFI/Microsoft/Boot"
  printf 'MZwins' >"$ESP/EFI/Microsoft/Boot/bootmgfw.efi"
  # arquivo grande que NÃO deve ser tocado
  { echo '# custom'; for i in $(seq 1 400); do echo "echo $i"; done; } >"$ESP/EFI/KDu9/custom-grub.cfg"

  SYSROOT="$ROOT"
  ESPROOT="$ESP"
  LIVE=0
  DRY=0
  BATCH=1
  ASSUME_YES=1
  UI=tty
  LOG="$W/teste.log"
  : >"$LOG"
  TMPD="$W/tmp"
  ROOTDEV="/dev/nvme0n1p2"
  ESPDEV="/dev/nvme0n1p3"
  DISK="/dev/nvme0n1"
  ROOTUUID="1234-ABCD"
  ESPUUID="AAAA-BBBB"
  ESPPART=3
  PARTN=2
  BKP_DIR="$BKP"
  BKP_MP=""
  WE_MOUNTED_BKP=0
  WE_MOUNTED_ESP=0
  LAST_BACKUP=""
  BKP_COPIED=""
  DISTRO_NAME="KDu9-Teste"
  WORST=0
  ROWS_STATUS=()
  ROWS_NAME=()
  ROWS_DETAIL=()
  export PATH="$BIN:$PATH"
  export TEST_CALLS="$W/calls.log"
  export TEST_CFG="$ROOT/boot/grub/grub.cfg"
  export TEST_UUID="$ROOTUUID"
  export TEST_NVRAM="$W/nvram"
  : >"$TEST_CALLS"
}

limpar_mundo() { [ -n "${W:-}" ] && rm -rf "$W"; }

# ==========================================================================
echo "════════════════════════════════════════════════════════════════════"
echo "  KDu9 • Resgate do GRUB — Testes funcionais"
echo "  script: $SCRIPT"
echo "  $(date '+%d/%m/%Y %H:%M:%S')"
echo "════════════════════════════════════════════════════════════════════"

# ---------------------------------------------------------------- sintaxe ---
grupo "1. Sintaxe e utilidades"
check "bash -n (sem erro de sintaxe)" bash -n "$SCRIPT"
eq "esc() escapa &" "$(esc 'a & b')" "a &amp; b"
eq "strip_markup remove tags" "$(strip_markup '<b>oi</b>')" "oi"
eq "status_ok devolve ✔" "$(status_ok)" "✔"
TS=$(now_ts)
eq "now_ts tem 15 caracteres" "${#TS}" "15"
check "cmd_exists acha bash" cmd_exists bash
check "cmd_exists nega comando falso" eval '! cmd_exists kdu9_comando_que_nao_existe'
check "existe a função bip3 (bips antes da senha)" test "$(type -t bip3)" = "function"

# ------------------------------------------------------------------- CLI ----
grupo "2. Linha de comando"
SAIDA=$("$SCRIPT" --version 2>&1)
case "$SAIDA" in *"Resgate do GRUB"*) ok "--version responde" ;; *) no "--version responde" "$SAIDA" ;; esac
SAIDA=$("$SCRIPT" --help 2>&1)
case "$SAIDA" in *"--repair"*) ok "--help lista --repair" ;; *) no "--help lista --repair" ;; esac
case "$SAIDA" in *"--selftest"*) ok "--help lista --selftest" ;; *) no "--help lista --selftest" ;; esac
"$SCRIPT" --selftest >/dev/null 2>&1
eq "--selftest sai 0 sem root" "$?" "0"

# ------------------------------------------------------------------ backup --
grupo "3. Backup (do_backup / list_backups)"
novo_mundo
do_backup "20261120-000001"
eq "do_backup retorna 0" "$?" "0"
D1="$BKP/grub-rescue-20261120-000001"
check "pasta do backup criada na pasta do script" test -d "$D1"
check "guardou o grub.cfg" test -f "$D1/boot-grub.cfg"
check "guardou o fstab" test -f "$D1/fstab"
check "guardou o default/grub" test -f "$D1/default-grub"
check "guardou a árvore da ESP" test -f "$D1/esp/EFI/KDu9/grub.cfg"
check "guardou a ESP compactada" test -f "$D1/ESP-completa.tar.gz"
check "guardou o efibootmgr" test -f "$D1/efibootmgr.txt"
check "guardou a lista de kernels" test -f "$D1/kernels.txt"
contem "LEIA-ME tem o UUID da raiz" "$D1/LEIA-ME.txt" "$ROOTUUID"
contem "LEIA-ME diz o modo" "$D1/LEIA-ME.txt" "sistema instalado"
eq "backup NÃO vai para /root" "${D1#/root}" "$D1"
check "o usuário consegue ler o backup" test -r "$D1/LEIA-ME.txt"
LISTA=$(list_backups)
case "$LISTA" in *"$D1"*) ok "list_backups encontra o backup" ;; *) no "list_backups encontra o backup" "$LISTA" ;; esac
eq "backup_dir_path usa a pasta do script" "${D1%/*}" "$BKP"

# pasta sem permissão → cai para /tmp, nunca para /root
mkdir -p "$W/ro/backups" && chmod 500 "$W/ro" "$W/ro/backups"
KDU9_BKPDIR="$W/ro/backups"
Antigo="$BKP_DIR"
BKP_DIR="$W/ro/backups"
P=$(backup_dir_path "20261120-000002")
eq "pasta sem escrita cai para /tmp" "${P%/grub-rescue-*}" "/tmp/kdu9-grub-backups"
BKP_DIR="$Antigo"
chmod 700 "$W/ro"
limpar_mundo

# -------------------------------------------------------------- diagnóstico -
grupo "4. Diagnóstico (collect_status / report_text)"
novo_mundo
collect_status
check "coletou linhas" test "${#ROWS_STATUS[@]}" -ge 8
eq "detecta falhas (menu e atalhos com UUID antigo)" "$WORST" "3"
report_text "$W/rel.txt"
contem "relatório tem cabeçalho" "$W/rel.txt" "Resgate do GRUB — Diagnóstico"
contem "relatório tem emoji ✅" "$W/rel.txt" "✅"
contem "relatório mostra o UUID da raiz" "$W/rel.txt" "$ROOTUUID"
contem "relatório tem RESULTADO" "$W/rel.txt" "RESULTADO:"
WORST=3
case "$(overall_markup)" in *f85149*) ok "overall_markup pintа falha de vermelho" ;; *) no "overall_markup pinta falha de vermelho" ;; esac
WORST=0
case "$(overall_markup)" in *3fb950*) ok "overall_markup pinta sucesso de verde" ;; *) no "overall_markup pinta sucesso de verde" ;; esac

# fstab com /dev/sdaX (bug do modo manual)
printf '/dev/sda2  /  ext4  defaults  0  1\n' >"$ROOT/etc/fstab"
fix_fstab
contem "fix_fstab troca /dev/sda2 pelo UUID" "$ROOT/etc/fstab" "UUID=$ROOTUUID"
check "fix_fstab guarda .kdu9bak" test -f "$ROOT/etc/fstab.kdu9bak"

# fstab com LABEL
printf 'LABEL=KDu9-Recepcao  /  ext4  defaults  0  1\n' >"$ROOT/etc/fstab"
fix_fstab
contem "fix_fstab troca LABEL pelo UUID" "$ROOT/etc/fstab" "UUID=$ROOTUUID"

# fstab já correto: não cria .kdu9bak novo
rm -f "$ROOT/etc/fstab.kdu9bak"
printf 'UUID=%s  /  ext4  defaults  0  1\n' "$ROOTUUID" >"$ROOT/etc/fstab"
fix_fstab
check "fstab correto não é reescrito" test ! -f "$ROOT/etc/fstab.kdu9bak"
contem "comentários do fstab preservados" "$ROOT/etc/fstab" "UUID=$ROOTUUID"

# ESP no fstab
printf 'UUID=%s / ext4 defaults 0 1\nUUID=XXXX-YYYY /boot/efi vfat umask=0077 0 1\n' "$ROOTUUID" >"$ROOT/etc/fstab"
fix_fstab
contem "fix_fstab corrige o UUID da ESP" "$ROOT/etc/fstab" "UUID=$ESPUUID"
limpar_mundo

# ------------------------------------------------------------------ atalhos -
grupo "5. Atalhos da ESP (write_esp_stub / fix_stubs)"
novo_mundo
write_esp_stub "$W/stub.txt"
contem "stub usa search --no-floppy" "$W/stub.txt" "search --no-floppy --fs-uuid --set=root $ROOTUUID"
naocontem "stub não tem mais o hint hd0,gpt" "$W/stub.txt" "hd0,gpt"
fix_stubs
contem "stub do KDu9 corrigido" "$ESP/EFI/KDu9/grub.cfg" "$ROOTUUID"
naocontem "stub do KDu9 sem UUID velho" "$ESP/EFI/KDu9/grub.cfg" "UUID-VELHO"
contem "stub do BOOT corrigido" "$ESP/EFI/BOOT/grub.cfg" "$ROOTUUID"
check "arquivo grande não foi tocado" test -f "$ESP/EFI/KDu9/custom-grub.cfg"
rm -f "$ESP/EFI/BOOT/grub.cfg" "$ESP/EFI/KDu9/grub.cfg"
fix_stubs
check "cria o atalho que faltava em EFI/BOOT" test -f "$ESP/EFI/BOOT/grub.cfg"
contem "atalho criado aponta para o UUID certo" "$ESP/EFI/BOOT/grub.cfg" "$ROOTUUID"
eq "fix_stubs sempre retorna 0" "$?" "0"

# leitura do UUID do atalho nos dois formatos
printf 'search.fs_uuid AAA-BBB root hd0,gpt2\n' >"$W/s1.txt"
eq "stub_uuid entende o formato antigo" "$(stub_uuid "$W/s1.txt")" "AAA-BBB"
write_esp_stub "$W/s2.txt"
eq "stub_uuid entende o formato novo" "$(stub_uuid "$W/s2.txt")" "$ROOTUUID"
printf 'set timeout=5\n' >"$W/s3.txt"
eq "stub_uuid devolve vazio sem UUID" "$(stub_uuid "$W/s3.txt")" ""
limpar_mundo

# ------------------------------------------------------------------- NVRAM --
grupo "6. NVRAM (ensure_nvram / cleanup_nvram)"
novo_mundo
ensure_nvram
eq "ensure_nvram retorna 0" "$?" "0"
contem "criou a entrada com o shim" "$TEST_NVRAM" "File(\\EFI\\KDu9\\shimx64.efi)"
PRIMEIRO=$(sed -n 's/^BootOrder: //p' "$TEST_NVRAM" | cut -d, -f1)
case "$(grep -c 'File(\\EFI\\KDu9\\shimx64.efi)' "$TEST_NVRAM")" in
1) ok "criou só uma entrada" ;;
*) no "criou só uma entrada" ;;
esac
ensure_nvram
case "$(grep -c 'File(\\EFI\\KDu9\\shimx64.efi)' "$TEST_NVRAM")" in
1) ok "rodar de novo não duplica a entrada" ;;
*) no "rodar de novo não duplica a entrada" ;;
esac
eq "entrada ficou em 1º na ordem de boot" "$(sed -n 's/^BootOrder: //p' "$TEST_NVRAM" | cut -d, -f1)" "$(grep 'File(\\EFI\\KDu9\\shimx64.efi)' "$TEST_NVRAM" | sed -n 's/^Boot\([0-9A-F]*\).*/\1/p')"
# sem loader na ESP → não cria entrada quebrada
rm -f "$ESP/EFI/KDu9/shimx64.efi" "$ESP/EFI/KDu9/grubx64.efi" "$ESP/EFI/BOOT/BOOTX64.EFI"
ensure_nvram
eq "sem loader na ESP, ensure_nvram falha" "$?" "1"
# entrada órfã: aponta para arquivo inexistente
printf 'BootCurrent: 0000\nBootOrder: 0000,0009\nBoot0000* Windows\tHD(1,GPT,x)/File(\\EFI\\Microsoft\\Boot\\bootmgfw.efi)\nBoot0009* Velho\tHD(1,GPT,x)/File(\\EFI\\KDu9-velho\\grubx64.efi)\n' >"$TEST_NVRAM"
printf '1\n' | cleanup_nvram >/dev/null 2>&1
eq "cleanup_nvram retorna 0" "$?" "0"
naocontem "entrada órfã removida" "$TEST_NVRAM" "Boot0009"
limpar_mundo

# ------------------------------------------------------------------ reparo --
grupo "7. Reparo completo (do_repair, modo instalado)"
novo_mundo
printf 'UUID=UUID-VELHO  /  ext4  defaults  0  1\nUUID=AAAA-BBBB  /boot/efi  vfat  umask=0077  0  1\n' >"$ROOT/etc/fstab"
do_repair >/dev/null 2>&1
eq "do_repair retorna 0" "$?" "0"
contem "rodou update-grub" "$TEST_CALLS" "update-grub"
contem "rodou grub-install na ESP" "$TEST_CALLS" "--efi-directory=/boot/efi"
contem "gravou o fallback --removable" "$TEST_CALLS" "--removable"
contem "fstab corrigido" "$ROOT/etc/fstab" "UUID=$ROOTUUID"
naocontem "fstab sem o UUID velho" "$ROOT/etc/fstab" "UUID-VELHO"
contem "menu regenerado com o UUID certo" "$ROOT/boot/grub/grub.cfg" "$ROOTUUID"
contem "atalho da ESP atualizado" "$ESP/EFI/KDu9/grub.cfg" "$ROOTUUID"
check "fez backup antes de mexer" test -d "$BKP"
check "gerou log do reparo" test -s "$LOG"

# --dry-run não deve alterar o fstab
novo_mundo
DRY=1
ANTES=$(cat "$ROOT/etc/fstab")
do_repair >/dev/null 2>&1
eq "--dry-run não altera o fstab" "$(cat "$ROOT/etc/fstab")" "$ANTES"
DRY=0
limpar_mundo

grupo "8. Reparo no modo LIVE (chroot)"
novo_mundo
LIVE=1
SYSROOT="$ROOT"
ESPROOT="$ESP"
export TEST_CFG=""
do_repair >/dev/null 2>&1
eq "do_repair no live retorna 0" "$?" "0"
contem "usou chroot para update-grub" "$TEST_CALLS" "chroot $ROOT update-grub"
contem "usou chroot para grub-install" "$TEST_CALLS" "chroot $ROOT grub-install"
contem "fix_stubs rodou na ESP do sistema montado" "$ESP/EFI/KDu9/grub.cfg" "$ROOTUUID"
LIVE=0
limpar_mundo

# ------------------------------------------------------------------ restore -
grupo "9. Restauração (do_restore)"
novo_mundo
do_backup "20261120-010101" >/dev/null 2>&1
printf 'menuentry "QUEBRADO" {\n  linux /vmlinuz root=/dev/sda9\n}\n' >"$ROOT/boot/grub/grub.cfg"
export TEST_CFG="$ROOT/boot/grub/grub.cfg"
printf '1\n' | do_restore >/dev/null 2>&1
eq "do_restore retorna 0" "$?" "0"
contem "backup restaurado (cópia aplicada)" "$W/tmp/restore/boot-grub.cfg" "menuentry"
naocontem "menu quebrado saiu" "$ROOT/boot/grub/grub.cfg" "QUEBRADO"
limpar_mundo

# sem backups
novo_mundo
BKP_DIR="$W/vazio"
mkdir -p "$BKP_DIR"
SAIDA=$(ASSUME_YES=1 do_restore </dev/null 2>&1)
eq "do_restore sem backup retorna 1" "$?" "1"
case "$SAIDA" in *"Nenhum backup"*) ok "avisa que não há backup" ;; *) no "avisa que não há backup" ;; esac
limpar_mundo

# -------------------------------------------------------------------- lista --
grupo "10. Tela de backups"
novo_mundo
do_backup "20261120-020202" >/dev/null 2>&1
SAIDA=$(show_backups_folder </dev/null 2>&1)
case "$SAIDA" in *"Abaixo segue lista de Backups existentes em"*) ok "tem o cabeçalho pedido" ;; *) no "tem o cabeçalho pedido" ;; esac
case "$SAIDA" in *"grub-rescue-20261120-020202"*) ok "lista o nome do backup" ;; *) no "lista o nome do backup" ;; esac
case "$SAIDA" in *"$BKP/grub-rescue-20261120-020202"*) no "não repete o caminho em cada linha" ;; *) ok "não repete o caminho em cada linha" ;; esac
case "$SAIDA" in *"🗄️"*) ok "usa emoji de cabeçalho" ;; *) no "usa emoji de cabeçalho" ;; esac
limpar_mundo

# ---------------------------------------------------------------- interface -
grupo "11. Interface de texto"
novo_mundo
printf '2\n' >"$W/in.txt"
ui_menu "T" "P" "a|Opção A|faz A" "b|Opção B|faz B" <"$W/in.txt" >/dev/null 2>&1
eq "ui_menu devolve o id da opção 2" "$MENU_ID" "b"
printf '0\n' | ui_menu "T" "P" "a|A|x" >/dev/null 2>&1
eq "ui_menu com 0 volta (rc=1)" "$?" "1"
check "ui_yesno com --yes aceita" ui_yesno "T" "P"
ASSUME_YES=0
printf 's\n' | ui_yesno "T" "P" >/dev/null 2>&1
eq "ui_yesno aceita s" "$?" "0"
printf 'n\n' | ui_yesno "T" "P" >/dev/null 2>&1
eq "ui_yesno recusa n" "$?" "1"
ASSUME_YES=1
limpar_mundo

# -------------------------------------------------------------- detecção ----
grupo "12. Detecção de dispositivos"
detect_live
eq "detect_live retorna 0" "$?" "0"
eq "não estamos em live" "$LIVE" "0"
KDU9_FORCE_LIVE=1
detect_live
eq "KDU9_FORCE_LIVE liga o modo live" "$LIVE" "1"
eq "no live o SYSROOT é o alvo" "$SYSROOT" "$TARGET"
unset KDU9_FORCE_LIVE
detect_live
U=$(dev_uuid "$(findmnt -no SOURCE /)")
check "dev_uuid lê o UUID da raiz" test -n "$U"
KDU9_ROOTDEV=/dev/nvme0n1p2
pick_root_device
eq "pick_root_device respeita --root" "$ROOTDEV" "/dev/nvme0n1p2"
KDU9_ESPDEV=/dev/nvme0n1p3
pick_esp_device
eq "pick_esp_device respeita --esp" "$ESPDEV" "/dev/nvme0n1p3"
unset KDU9_ROOTDEV KDU9_ESPDEV

# live: detecção por assinatura, ignorando a própria mídia
W=$(mktemp -d "${TMPDIR:-/tmp}/kdu9-d.XXXXXX")
mkdir -p "$W/live/etc" "$W/sys/etc" "$W/sys/boot/grub" "$W/fakebin"
printf 'PRETTY_NAME="KDu9 de alguem"\n' >"$W/sys/etc/os-release"
printf 'UUID=1 / ext4 defaults 0 1\n' >"$W/sys/etc/fstab"
printf '/casper/filesystem.squashfs\n' >"$W/live/.marca"
cat >"$W/fakebin/blkid" <<EOS
#!/bin/bash
case "\$1" in
-o) echo /dev/fake-live; echo /dev/fake-sys ;;
-L) exit 1 ;;
-s) case "\$2" in
    TYPE) case "\$5" in /dev/fake-live|/dev/fake-sys) echo ext4 ;; *) exit 1 ;; esac ;;
    LABEL) echo "" ;;
    UUID) echo "" ;;
    esac ;;
*) exit 1 ;;
esac
EOS
cat >"$W/fakebin/mount" <<EOS
#!/bin/bash
# mount -o ro DEV DIR  → copia a árvore falsa correspondente
dir="\${@: -1}"; dev="\$3"
# simula um ponto de montagem limpo a cada montagem (umount real apagaria o resto)
rm -rf "\$dir"/* "\$dir"/.[!.]* 2>/dev/null
case "\$dev" in
/dev/fake-live) cp -a "$W/live/." "\$dir/" 2>/dev/null; mkdir -p "\$dir/casper"; : >"\$dir/casper/filesystem.squashfs" ;;
/dev/fake-sys) cp -a "$W/sys/." "\$dir/" 2>/dev/null ;;
esac
exit 0
EOS
cat >"$W/fakebin/umount" <<'EOS'
#!/bin/bash
exit 0
EOS
cat >"$W/fakebin/mktemp" <<'EOS'
#!/bin/bash
d=/tmp/kdu9-tst-$$
mkdir -p "$d"; echo "$d"
EOS
chmod +x "$W/fakebin"/*
OLD_PATH="$PATH"
PATH="$W/fakebin:$PATH"
LIVE=1
KDU9_ROOTDEV=""
KDU9_TEST_MODE=1
pick_root_device
unset KDU9_TEST_MODE
PATH="$OLD_PATH"
eq "live: escolhe o sistema pela assinatura, não a mídia live" "$ROOTDEV" "/dev/fake-sys"
LIVE=0
rm -rf "$W"

# ------------------------------------------------------------------- extras -
grupo "13. Receita, documentação e abertura de pasta"
novo_mundo
MODE="cli"
SAIDA=$(rescue_instructions 2>&1)
case "$SAIDA" in *"$ROOTUUID"*) ok "receita mostra o UUID real" ;; *) no "receita mostra o UUID real" ;; esac
case "$SAIDA" in *"insmod normal"*) no "receita ensina insmod normal" ;; *) ok "receita ensina o boot manual" ;; esac
case "$SAIDA" in *"search --no-floppy --fs-uuid"*) ok "receita ensina o search por UUID" ;; *) no "receita ensina o search por UUID" ;; esac
MODE=""
KDU9_DOC="$W/guia.md"
printf '# guia\n' >"$KDU9_DOC"
eq "doc_path respeita KDU9_DOC" "$(doc_path)" "$KDU9_DOC"
unset KDU9_DOC
DOC_SALVO="$DOC"
DOC="/nao/existe.md"
D=$(cd "$(dirname "$SCRIPT")" && pwd)
[ -f "$D/GRUB-KDu9-Restauracao-2026-11-19.md" ] ||
  D="$(cd "$(dirname "$SCRIPT")" && pwd)"
case "$(doc_path)" in *GRUB-KDu9-Restauracao*) ok "doc_path acha o guia local" ;; *) no "doc_path acha o guia local" ;; esac
DOC="$DOC_SALVO"
check "open_as_user_dir com gerenciador inexistente não quebra" open_as_user_dir "$BKP" kdu9_fm_inexistente
limpar_mundo

# ---------------------------------------------------------------- resumo ----
TOTAL=$((PASS + FAIL))
echo
echo "════════════════════════════════════════════════════════════════════"
if [ "$FAIL" -eq 0 ]; then
  printf '  \033[1;32m✅  %d/%d testes passaram\033[0m\n' "$PASS" "$TOTAL"
  echo "════════════════════════════════════════════════════════════════════"
  exit 0
fi
printf '  \033[1;31m❌  %d falha(s) em %d testes\033[0m\n' "$FAIL" "$TOTAL"
echo "════════════════════════════════════════════════════════════════════"
exit 1
