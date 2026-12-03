#!/bin/bash
# ==========================================================================
# Projeto          : Linux KDu9-Ion-Final (Index Data)
# Script           : KDu9-Grub-Rescue
# Criado em        : 19/11/2026 — depois do incidente do prompt `grub>`
# Desenvolvedores  : SuporteTecnicoID — www.indexdata.com.br
# Identidade       : Royal Blue (#4169E1)
# --------------------------------------------------------------------------
# Automatiza a recuperação do GRUB descrita em:
#   /media/*/KDu9-Bkp/GRUB-KDu9-Restauracao-2026-11-19.md
#
# Dois cenários suportados:
#   1) Rodando DENTRO do sistema instalado (manutenção, pós-clonagem, kernel novo)
#   2) Rodando a partir do LIVE USB (sistema não sobe / cai no `grub>`)
#
# Uso:
#   KDu9-Grub-Rescue            → painel gráfico (ou menu de texto sem X)
#   KDu9-Grub-Rescue --diag     → só diagnóstico (retorna 0=ok 2=aviso 3=problema)
#   KDu9-Grub-Rescue --backup   → só backup
#   KDu9-Grub-Rescue --repair   → repara (pede confirmação)
#   KDu9-Grub-Rescue --repair --yes   → repara sem perguntar
#   KDu9-Grub-Rescue --dry-run  → mostra o que faria, sem alterar nada
# ==========================================================================

APP_NAME="KDu9 • Resgate do GRUB"
APP_VERSION="1.1.0"
SELF_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ICON="${KDU9_ICON:-$SELF_DIR/icones/KDu9-Logo.png}"
ICON2="$SELF_DIR/icones/Grub-SSD.png"
# Tema escuro Royal Blue (igual ao relatorio do build)
export GTK_THEME=KDu9Royal
export XDG_DATA_DIRS="$SELF_DIR:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
# Tema escuro no estilo do relatorio do build (Royal Blue #4169E1)
YAD_CSS='* { background-color: #1a1a2e; color: #e6edf3; } window { background-color: #1a1a2e; } button { background-color: #4169E1; color: #ffffff; border-radius: 4px; } label { color: #e6edf3; }'
DOC="${KDU9_DOC:-$SELF_DIR/docs/GRUB-KDu9-Restauracao-2026-11-19.md}"

# procura o guia em todos os lugares possíveis (instalado, live, pendrive)
doc_path() {
  local c
  for c in "${KDU9_DOC:-}" \
           "$(dirname "${BASH_SOURCE[0]}")/docs/GRUB-KDu9-Restauracao-2026-11-19.md" \
           "$(dirname "${BASH_SOURCE[0]}")/GRUB-KDu9-Restauracao-2026-11-19.md" \
           "$DOC" \
           /media/*/KDu9-Bkp/GRUB-KDu9-Restauracao-2026-11-19.md; do
    [ -n "$c" ] && [ -f "$c" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}
DEFAULT_ROOT_LABEL="KDu9"
DEFAULT_ESP_LABEL="BOOTEFI"
DEFAULT_BOOTLOADER_ID="KDu9"
BACKUP_LABEL="KDu9-Bkp"

LIVE=0
ROOTDEV=""
ESPDEV=""
ROOTUUID=""
ESPUUID=""
DISK=""
ESPPART=0
PARTN=0
SYSROOT=""
ESPROOT=""
HDHINT="hd0,gpt1"
DISTRO_NAME=""
WE_MOUNTED_ESP=0
SYSROOT_PREMOUNTED=0
WE_MOUNTED_BKP=0
BKP_MP=""

TARGET="/mnt/kdu9-rescue"
BKP_MNT="/mnt/kdu9-bkp"
# Pasta onde os backups sao gravados: a MESMA do script (legivel pelo usuario).
# Antes eram gravados em /root/grub-rescue-*, que o usuario nao consegue abrir.
if [ -n "${KDU9_BKPDIR:-}" ]; then
  BKP_DIR="$KDU9_BKPDIR"
else
  BKP_DIR="$SELF_DIR/backups"
fi

UI="tty"
ASSUME_YES=0
DRY=0
BATCH=0
MODE=""
LOG=""
PROG_FIFO=""
PROG_FD=
PROG_PID=""

TMPD=""

ROWS_STATUS=()
ROWS_NAME=()
ROWS_DETAIL=()
WORST=0
LAST_BACKUP=""
LAST_ERR=""

# ---------------------------------------------------------------- cores ----
if [ -t 1 ]; then
  C_TITLE=$'\033[1;38;5;69m'
  C_ACC=$'\033[38;5;75m'
  C_OK=$'\033[1;38;5;82m'
  C_WARN=$'\033[1;38;5;214m'
  C_BAD=$'\033[1;38;5;196m'
  C_DIM=$'\033[38;5;244m'
  C_B=$'\033[1m'
  C_0=$'\033[0m'
else
  C_TITLE=""; C_ACC=""; C_OK=""; C_WARN=""; C_BAD=""; C_DIM=""; C_B=""; C_0=""
fi

# ------------------------------------------------------------- utilidades --
cmd_exists() { command -v "$1" >/dev/null 2>&1; }

esc() {
  local s="$1"
  s="${s//&/&amp;}"
  s="${s//</&lt;}"
  s="${s//>/&gt;}"
  printf '%s' "$s"
}

strip_markup() { printf '%s' "$1" | sed -e 's/<[^>]*>//g'; }

now_ts() { date +%Y%m%d-%H%M%S; }

log() {
  local msg="$*"
  [ -n "$LOG" ] && printf '%s %s\n' "$(date '+%H:%M:%S')" "$msg" >>"$LOG"
  return 0
}

log_cmd() { log "\$ $*"; }

run() {
  log_cmd "$@"
  if [ "$DRY" = 1 ]; then
    log "  (dry-run — não executado)"
    return 0
  fi
  "$@" >>"${LOG:-/dev/null}" 2>&1
  local rc=$?
  if [ "$rc" -ne 0 ]; then
    LAST_ERR=$(tail -n 6 "$LOG" 2>/dev/null)
    log "  !! falhou (rc=$rc)"
  fi
  return "$rc"
}

run_quiet() {
  log_cmd "$@"
  if [ "$DRY" = 1 ]; then return 0; fi
  "$@" >>"${LOG:-/dev/null}" 2>&1
}

# Roda um comando dentro do sistema instalado (chroot no modo live)
T() {
  if [ "$LIVE" = 1 ]; then
    log_cmd "chroot $SYSROOT $*"
    if [ "$DRY" = 1 ]; then return 0; fi
    chroot "$SYSROOT" "$@" >>"${LOG:-/dev/null}" 2>&1
  else
    log_cmd "$@"
    if [ "$DRY" = 1 ]; then return 0; fi
    "$@" >>"${LOG:-/dev/null}" 2>&1
  fi
}

# efibootmgr: no live, usa o do sistema instalado (chroot) se o live não tiver
eb() {
  if [ "$LIVE" = 1 ] && ! cmd_exists efibootmgr; then
    chroot "$SYSROOT" efibootmgr "$@" 2>/dev/null
  else
    efibootmgr "$@" 2>/dev/null
  fi
}

eb_run() {
  log_cmd "efibootmgr $*"
  if [ "$DRY" = 1 ]; then return 0; fi
  if [ "$LIVE" = 1 ] && ! cmd_exists efibootmgr; then
    chroot "$SYSROOT" efibootmgr "$@" >>"${LOG:-/dev/null}" 2>&1
  else
    efibootmgr "$@" >>"${LOG:-/dev/null}" 2>&1
  fi
}

# Avisa quem está longe da tela: 3 bips antes de pedir a senha.
bip3() {
  local som="/usr/share/sounds/freedesktop/stereo/bell.oga" i=0
  while [ "$i" -lt 3 ]; do
    i=$((i + 1))
    if command -v paplay >/dev/null 2>&1 && [ -r "$som" ]; then
      paplay "$som" >/dev/null 2>&1 || printf '\a'
    elif command -v pw-play >/dev/null 2>&1 && [ -r "$som" ]; then
      pw-play "$som" >/dev/null 2>&1 || printf '\a'
    else
      printf '\a'
    fi
    sleep 0.2
  done
}

# ==========================================================================
#                               INTERFACE
# ==========================================================================

ui_init() {
  if [ -n "${KDU9_UI:-}" ]; then
    UI="$KDU9_UI"
    return
  fi
  if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && cmd_exists yad; then
    UI="yad"
  elif [ -t 0 ] && cmd_exists whiptail; then
    UI="whiptail"
  else
    UI="tty"
  fi
}

ui_msg() { # título, texto (markup), ícone
  local title="$1" text="$2" img="${3:-dialog-information}"
  case "$UI" in
  yad)
    yad --title="$title" --window-icon="$ICON" --image="$img" --text="$text" \
      --text-align=center --width=600 --button="Entendi!gtk-ok:0" \
      --center --skip-taskbar >/dev/null 2>&1
    ;;
  whiptail)
    whiptail --title "$title" --msgbox "$(strip_markup "$text")" 18 76
    ;;
  *)
    printf '\n%s%s%s\n' "$C_B" "$(strip_markup "$title")" "$C_0"
    printf '%s\n' "$(strip_markup "$text")"
    [ -t 0 ] && read -rp "Pressione Enter para continuar..." _ || true
    ;;
  esac
}

ui_error() {
  log "ERRO: $(strip_markup "$2")"
  case "$UI" in
  yad) ui_msg "$1" "<span foreground='#f85149' size='large'><b>$(esc "$(strip_markup "$2")")</b></span>" dialog-error ;;
  *) ui_msg "$1" "$2" ;;
  esac
}

ui_yesno() { # título, pergunta; 0 = sim
  local title="$1" text="$2"
  if [ "$ASSUME_YES" = 1 ]; then return 0; fi
  [ "$DRY" = 1 ] && return 0
  case "$UI" in
  yad)
    yad --title="$title" --window-icon="$ICON" --image=dialog-question --text="$text" \
      --text-align=center --width=600 --center --skip-taskbar \
      --button="Sim!gtk-yes:0" --button="Não!gtk-no:1" >/dev/null 2>&1
    ;;
  whiptail)
    whiptail --title "$title" --yesno "$(strip_markup "$text")" 18 76
    ;;
  *)
    printf '\n%s%s%s\n%s\n' "$C_B" "$title" "$C_0" "$(strip_markup "$text")"
    local r
    read -rp "Confirmar? [s/N] " r
    [[ "$r" =~ ^[sSyY]$ ]]
    ;;
  esac
}

ui_input() { # título, texto, valor padrão → UI_VALUE
  local title="$1" text="$2" def="${3:-}"
  UI_VALUE=""
  case "$UI" in
  yad)
    UI_VALUE=$(yad --title="$title" --window-icon="$ICON" --entry --text="$text" \
      --entry-text="$def" --width=600 --center --skip-taskbar \
      --button="OK!gtk-ok:0" --button="Cancelar!gtk-cancel:1" 2>/dev/null)
    [ $? -ne 0 ] && return 1
    ;;
  whiptail)
    UI_VALUE=$(whiptail --title "$title" --inputbox "$(strip_markup "$text")" 12 76 "$def" 3>&1 1>&2 2>&3) || return 1
    ;;
  *)
    printf '\n%s%s%s\n%s\n' "$C_B" "$title" "$C_0" "$(strip_markup "$text")"
    read -rp "Valor [$def]: " UI_VALUE
    [ -z "$UI_VALUE" ] && UI_VALUE="$def"
    ;;
  esac
  return 0
}

# Menu: argumentos no formato "id|rótulo|detalhe". Resultado em MENU_ID.
MENU_ID=""
ui_menu() {
  local title="$1" prompt="$2"; shift 2
  local specs=("$@")
  MENU_ID=""
  local spec rows="" out=""

  case "$UI" in
  yad)
    # Painel de botões (mesmo mecanismo do relatório do build).
    # O corpo lista o que cada opção faz; os botões executam.
    local body="" spec i=0
    for spec in "${specs[@]}"; do
      local l="${spec#*|}"; l="${l%%|*}"
      local d="${spec##*|}"
      body+="•  <b>$(esc "$l")</b> — $(esc "$d")"$'\n'
    done
    local args=(--form --title="$title" --window-icon="$ICON" \
      --text="$prompt"$'\n'"$body" --width=860 --center --skip-taskbar)
    for spec in "${specs[@]}"; do
      i=$((i + 1))
      local lbl="${spec#*|}"; lbl="${lbl%%|*}"
      args+=(--button="$(strip_markup "$lbl"):$((100 + i))")
    done
    args+=(--button="Voltar:1")
    yad "${args[@]}" >/dev/null 2>&1
    local rc=$?
    # 101..N = botões de opção; qualquer outra coisa (Voltar, Esc, fechar) cancela
    if [ "$rc" -lt 101 ] || [ "$rc" -gt $((100 + ${#specs[@]})) ]; then
      return 1
    fi
    MENU_ID="${specs[$((rc - 101))]%%|*}"
    ;;
  whiptail)
    local items=() tag item
    for spec in "${specs[@]}"; do
      tag="${spec%%|*}"; spec="${spec#*|}"
      item="$(strip_markup "${spec%%|*}")"
      case "$spec" in
      *'|'*) item="$item — $(strip_markup "${spec#*|}")" ;;
      esac
      items+=("$tag" "$item")
    done
    out=$(whiptail --title "$title" --menu "$(strip_markup "$prompt")" 22 84 12 "${items[@]}" 3>&1 1>&2 2>&3) || return 1
    MENU_ID="$out"
    ;;
  *)
    local i=0
    printf '\n%s%s%s\n%s\n' "$C_B" "$(strip_markup "$title")" "$C_0" "$(strip_markup "$prompt")"
    for spec in "${specs[@]}"; do
      i=$((i + 1))
      local lbl="${spec#*|}"; lbl="${lbl%%|*}"
      local dsc="${spec##*|}"
      printf '  %s%2d)%s %-42s %s%s%s\n' "$C_ACC" "$i" "$C_0" "$lbl" "$C_DIM" "$dsc" "$C_0"
    done
    printf '\n  %s 0)%s Voltar\n' "$C_ACC" "$C_0"
    local pick
    read -rp "Escolha: " pick
    [[ "$pick" =~ ^[0-9]+$ ]] || return 1
    [ "$pick" -eq 0 ] && return 1
    [ "$pick" -gt "${#specs[@]}" ] && return 1
    MENU_ID="${specs[$((pick - 1))]%%|*}"
    ;;
  esac
  return 0
}

ui_textfile() { # título, arquivo, [botão extra]
  local title="$1" file="$2"
  case "$UI" in
  yad)
    yad --text-info --title="$title" --filename="$file" --width=900 --height=620 \
      --fontname="Monospace 10" --wrap --center --skip-taskbar \
      --button="Fechar!gtk-close:0" 2>/dev/null
    ;;
  whiptail)
    whiptail --title "$title" --scrolltext --textbox "$file" 34 100
    ;;
  *)
    clear
    printf '%s%s%s\n' "$C_TITLE" "$title" "$C_0"
    sed 's/^/  /' "$file"
    printf '\n'
    read -rp "Enter para voltar..." _ || true
    ;;
  esac
}

tty_bar() {
  local pct="$1" msg="$2" width=32 filled i bar pad
  filled=$((pct * width / 100))
  printf -v bar '%*s' "$filled" ''
  bar="${bar// /█}"
  printf -v pad '%*s' "$((width - filled))" ''
  pad="${pad// /░}"
  if [ -t 1 ]; then
    printf '\r  %s%s%s%s %3d%%  %-46s' "$C_ACC" "$bar" "$C_DIM" "$pad" "$pct" "$msg"
  else
    printf '  [%3d%%] %s\n' "$pct" "$msg"
  fi
  [ "$pct" -ge 100 ] && printf '\n'
}

progress_init() {
  PROG_TITLE="$1"; PROG_TOTAL="${2:-1}"; PROG_PCT=0
  case "$UI" in
  yad)
    PROG_FIFO=$(mktemp -u "${TMPD}/prog.XXXXXX")
    mkfifo "$PROG_FIFO"
    yad --progress --title="$PROG_TITLE" --window-icon="$ICON" --width=580 \
      --auto-close --no-cancel --no-buttons --skip-taskbar --center \
      --text="Aguarde — o KDu9 está ajustando o boot..." \
      <"$PROG_FIFO" >/dev/null 2>&1 &
    PROG_PID=$!
    exec {PROG_FD}<>"$PROG_FIFO"
    printf '#Preparando...\n0\n' >&"$PROG_FD" 2>/dev/null || true
    ;;
  whiptail)
    PROG_FIFO=$(mktemp -u "${TMPD}/prog.XXXXXX")
    mkfifo "$PROG_FIFO"
    (whiptail --title "$PROG_TITLE" --gauge "Preparando..." 10 78 0 <"$PROG_FIFO") &
    PROG_PID=$!
    exec {PROG_FD}<>"$PROG_FIFO"
    ;;
  *)
    printf '\n%s%s%s\n' "$C_TITLE" "  $PROG_TITLE" "$C_0"
    ;;
  esac
}

progress_step() {
  local msg="$1"
  PROG_PCT=$((PROG_PCT + 1))
  local total=$PROG_TOTAL
  [ "$total" -lt 1 ] && total=1
  local pct=$((PROG_PCT * 100 / total))
  [ "$pct" -gt 100 ] && pct=100
  log "==> $msg"
  case "$UI" in
  yad) printf '#%s\n%s\n' "$(printf '%s' "$msg" | sed 's/[#%]//g')" "$pct" >&"$PROG_FD" 2>/dev/null || true ;;
  whiptail) printf '%s\n' "$pct" >&"$PROG_FD" 2>/dev/null || true ;;
  *) tty_bar "$pct" "$msg" ;;
  esac
}

progress_finish() {
  local msg="${1:-Concluído.}"
  case "$UI" in
  yad)
    if [ -n "${PROG_FD:-}" ]; then
      printf '#%s\n100\n' "$msg" >&"$PROG_FD" 2>/dev/null || true
      exec {PROG_FD}>&- 2>/dev/null || true
      PROG_FD=""
    fi
    [ -n "$PROG_PID" ] && wait "$PROG_PID" 2>/dev/null
    rm -f "$PROG_FIFO"
    ;;
  whiptail)
    if [ -n "${PROG_FD:-}" ]; then
      printf '100\n' >&"$PROG_FD" 2>/dev/null || true
      exec {PROG_FD}>&- 2>/dev/null || true
      PROG_FD=""
    fi
    [ -n "$PROG_PID" ] && wait "$PROG_PID" 2>/dev/null
    rm -f "$PROG_FIFO"
    ;;
  *)
    tty_bar 100 "$msg"
    ;;
  esac
  PROG_PID=""
}

# ==========================================================================
#                             DESCOBERTA
# ==========================================================================

detect_live() {
  LIVE=0
  # gancho de teste/homologação: simula o pendrive sem reiniciar a máquina
  if [ "${KDU9_FORCE_LIVE:-0}" = 1 ]; then
    LIVE=1
    SYSROOT="$TARGET"
    return 0
  fi
  if grep -qsE 'boot=casper|boot=live' /proc/cmdline; then LIVE=1; fi
  if [ -d /cdrom ] && findmnt -no FSTYPE / 2>/dev/null | grep -qx 'overlay'; then LIVE=1; fi
  case "$(findmnt -no FSTYPE / 2>/dev/null)" in
  overlay | squashfs | aufs) LIVE=1 ;;
  esac
  if [ "$LIVE" = 1 ]; then
    SYSROOT="$TARGET"
  else
    SYSROOT=""
  fi
}

# É um dispositivo de bloco? (KDU9_TEST_MODE=1 permite dispositivos falsos
# nos testes automatizados — nunca use isso para reparar de verdade)
dev_ok() { [ -b "$1" ] || [ "${KDU9_TEST_MODE:-0}" = 1 ]; }

dev_uuid() {
  local u
  u=$(blkid -s UUID -o value "$1" 2>/dev/null | head -1)
  if [ -z "$u" ]; then
    u=$(lsblk -no UUID "$1" 2>/dev/null | head -1 | tr -d '[:space:]')
  fi
  printf '%s' "$u"
}

set_disk_info() {
  DISK=$(lsblk -no PKNAME "$ESPDEV" 2>/dev/null | head -1 | tr -d '[:space:]')
  [ -z "$DISK" ] && DISK=$(lsblk -no PKNAME "$ROOTDEV" 2>/dev/null | head -1 | tr -d '[:space:]')
  [ -n "$DISK" ] && DISK="/dev/$DISK"
  ESPPART=$(lsblk -no PARTN "$ESPDEV" 2>/dev/null | head -1 | tr -d '[:space:]')
  PARTN=$(lsblk -no PARTN "$ROOTDEV" 2>/dev/null | head -1 | tr -d '[:space:]')
  ESPPART="${ESPPART:-0}"; PARTN="${PARTN:-1}"
  HDHINT="hd0,gpt${PARTN}"
  ROOTUUID=$(dev_uuid "$ROOTDEV")
  ESPUUID=$(dev_uuid "$ESPDEV")
}

pick_root_device() {
  if [ -n "${KDU9_ROOTDEV:-}" ]; then
    ROOTDEV="$KDU9_ROOTDEV"
    return 0
  fi
  # 1) rótulo direto (KDu9-*, Maq-*, etc.): tenta vários padrões comuns
  local dev label
  for label in "$DEFAULT_ROOT_LABEL" "KDu9" "KDu9-Ion" "KDu9-Ion-Final" \
              "$(hostname -s 2>/dev/null)" "Maq-$(hostname -s 2>/dev/null)" ; do
    [ -z "$label" ] && continue
    dev=$(blkid -L "$label" 2>/dev/null | head -1)
    if [ -n "$dev" ]; then
      ROOTDEV="$dev"
      return 0
    fi
  done
  # 2) rótulo parcial: qualquer partição cujo rótulo contenha "KDu" ou "kdu"
  while IFS= read -r dev; do
    dev_ok "$dev" || continue
    label=$(blkid -s LABEL -o value "$dev" 2>/dev/null)
    case "$label" in *[Kk][Dd][Uu]*) ROOTDEV="$dev"; return 0 ;; esac
  done < <(blkid -o device 2>/dev/null)

  # 3) modo live: monta cada ext4 read-only e procura assinatura do KDu9
  if [ "$LIVE" = 1 ]; then
    local tmpd p fs marker
    tmpd=$(mktemp -d /tmp/kdu9-root.XXXXXX 2>/dev/null) || tmpd=/tmp/kdu9-root
    mkdir -p "$tmpd"
    for p in $(blkid -o device 2>/dev/null); do
      dev_ok "$p" || continue
      fs=$(blkid -s TYPE -o value "$p" 2>/dev/null)
      case "$fs" in ext2|ext3|ext4) ;; *) continue ;; esac
      # pula a própria mídia live
      findmnt -no SOURCE / 2>/dev/null | grep -qx "$p" && continue
      mount -o ro "$p" "$tmpd" 2>/dev/null || continue
      # a própria mídia live (casper/live/.disk) nunca é o sistema instalado
      if [ -d "$tmpd/casper" ] || [ -d "$tmpd/live" ] || [ -d "$tmpd/.disk" ]; then
        umount "$tmpd" 2>/dev/null
        continue
      fi
      marker=""
      if [ -r "$tmpd/etc/os-release" ]; then
        grep -qiE 'kdu|index.?data|linux-kdu' "$tmpd/etc/os-release" 2>/dev/null && marker=1
      fi
      if [ -z "$marker" ] && [ -r "$tmpd/etc/hostname" ]; then
        grep -qiE 'kdu' "$tmpd/etc/hostname" 2>/dev/null && marker=1
      fi
      if [ -z "$marker" ] && [ -r "$tmpd/etc/kdu9-version" ]; then
        marker=1
      fi
      # tem cara de sistema instalado? (sem fstab não há o que reparar)
      if [ "$marker" = 1 ] && [ ! -f "$tmpd/etc/fstab" ]; then
        marker=""
      fi
      umount "$tmpd" 2>/dev/null
      if [ "$marker" = 1 ]; then
        ROOTDEV="$p"
        rmdir "$tmpd" 2>/dev/null
        return 0
      fi
    done
    rmdir "$tmpd" 2>/dev/null
  fi

  # 4) fallback: lista todos os ext4 para o usuário escolher
  local specs=() p fs label size
  while IFS= read -r p; do
    dev_ok "$p" || continue
    fs=$(blkid -s TYPE -o value "$p" 2>/dev/null)
    case "$fs" in ext2 | ext3 | ext4) ;; *) continue ;; esac
    label=$(blkid -s LABEL -o value "$p" 2>/dev/null)
    size=$(lsblk -dno SIZE "$p" 2>/dev/null)
    specs+=("$p|$p ${label:-sem rótulo}|${fs} • ${size:-?}")
  done < <(blkid -o device 2>/dev/null)
  [ "${#specs[@]}" -eq 0 ] && return 1
  if [ "${#specs[@]}" -eq 1 ]; then
    ROOTDEV="${specs[0]%%|*}"
    return 0
  fi
  ui_menu "Qual é a partição raiz?" \
    "<b>Não encontrei a partição do KDu9 automaticamente.</b>\nEscolha a partição que contém o sistema (geralmente a maior ext4)." \
    "${specs[@]}" || return 1
  ROOTDEV="$MENU_ID"
}

pick_esp_device() {
  if [ -n "${KDU9_ESPDEV:-}" ]; then
    ESPDEV="$KDU9_ESPDEV"
    return 0
  fi
  local dev
  dev=$(blkid -L "$DEFAULT_ESP_LABEL" 2>/dev/null | head -1)
  if [ -n "$dev" ]; then
    ESPDEV="$dev"
    return 0
  fi
  local specs=() p fs label size
  while IFS= read -r p; do
    dev_ok "$p" || continue
    fs=$(blkid -s TYPE -o value "$p" 2>/dev/null)
    [ "$fs" = "vfat" ] || continue
    label=$(blkid -s LABEL -o value "$p" 2>/dev/null)
    size=$(lsblk -dno SIZE "$p" 2>/dev/null)
    specs+=("$p|$p ${label:-sem rótulo}|FAT • ${size:-?}")
  done < <(blkid -o device 2>/dev/null)
  [ "${#specs[@]}" -eq 0 ] && return 1
  if [ "${#specs[@]}" -eq 1 ]; then
    ESPDEV="${specs[0]%%|*}"
    return 0
  fi
  ui_menu "Qual é a partição EFI (ESP)?" \
    "<b>Não encontrei o rótulo ${DEFAULT_ESP_LABEL}.</b>\nEscolha a partição FAT32 que guarda a pasta EFI." \
    "${specs[@]}" || return 1
  ESPDEV="$MENU_ID"
}

detect_all() {
  detect_live
  if [ "$LIVE" = 1 ]; then
    SYSROOT="$TARGET"
    ESPROOT="$SYSROOT/boot/efi"
    pick_root_device || { ui_error "Detecção" "Não encontrei a partição raiz do sistema KDu9.\nUse: $0 --root /dev/sdXN"; return 1; }
    pick_esp_device || { ui_error "Detecção" "Não encontrei a partição EFI (ESP).\nUse: $0 --esp /dev/sdXN"; return 1; }
  else
    SYSROOT=""
    if [ -n "${KDU9_ROOTDEV:-}" ]; then
      ROOTDEV="$KDU9_ROOTDEV"
    else
      ROOTDEV=$(readlink -f "$(findmnt -no SOURCE /)")
    fi
    if [ -n "${KDU9_ESPDEV:-}" ]; then
      ESPDEV="$KDU9_ESPDEV"
    elif findmnt -no TARGET /boot/efi >/dev/null 2>&1; then
      ESPDEV=$(readlink -f "$(findmnt -no SOURCE /boot/efi)")
    else
      pick_esp_device || { ui_error "Detecção" "A partição EFI não está montada e não foi encontrada."; return 1; }
    fi
    ESPROOT="/boot/efi"
  fi

  [ -b "$ROOTDEV" ] || { ui_error "Detecção" "Dispositivo inválido: $ROOTDEV"; return 1; }
  [ -b "$ESPDEV" ] || { ui_error "Detecção" "Dispositivo inválido: $ESPDEV"; return 1; }

  set_disk_info

  if [ "$LIVE" = 1 ]; then
    mkdir -p "$SYSROOT"
    if ! mountpoint -q "$SYSROOT"; then
      local ja
      ja=$(findmnt -no TARGET --source "$ROOTDEV" 2>/dev/null | head -1)
      if [ -n "$ja" ] && [ "$ja" != "/" ]; then
        # já montada (pelo usuário ou por uma execução anterior): reaproveita
        SYSROOT="$ja"
        ESPROOT="$SYSROOT/boot/efi"
        SYSROOT_PREMOUNTED=1
        log "Reaproveitando $ROOTDEV já montado em $SYSROOT"
      else
        run mount -o ro "$ROOTDEV" "$SYSROOT" || {
          ui_error "Montagem" "Não consegui montar $ROOTDEV em $SYSROOT."
          return 1
        }
        SYSROOT_PREMOUNTED=0
      fi
    fi
    DISTRO_NAME=$(sed -n 's/^PRETTY_NAME="\(.*\)"/\1/p' "$SYSROOT/etc/os-release" 2>/dev/null)
  else
    DISTRO_NAME=$(sed -n 's/^PRETTY_NAME="\(.*\)"/\1/p' /etc/os-release 2>/dev/null)
  fi
  [ -z "$DISTRO_NAME" ] && DISTRO_NAME="KDu9"
  return 0
}

# ----------------------------------------------------------------- montagem
ACTIVE_MOUNTS=()

# montagens acontecem mesmo em --dry-run: só as ESCRITAS são simuladas
mnt() {
  log_cmd "$@"
  "$@" >>"${LOG:-/dev/null}" 2>&1
}

mount_once() { # ponto, tipo (root|esp|bind), origem, opções
  local mp="$1" kind="$2" src="$3" opts="${4:-}"
  if mountpoint -q "$mp" 2>/dev/null; then
    if [ "$opts" = "rw" ] && findmnt -no OPTIONS "$mp" 2>/dev/null | grep -qw ro; then
      mnt mount -o remount,rw "$mp" || return 1
    fi
    return 0
  fi
  mkdir -p "$mp"
  case "$kind" in
  bind) mnt mount --bind "$src" "$mp" ;;
  *) mnt mount ${opts:+-o "$opts"} "$src" "$mp" ;;
  esac || return 1
  ACTIVE_MOUNTS+=("$mp")
  return 0
}

# Garante que um ponto de montagem esteja gravável (a raiz é montada ro na
# detecção; sem isto o reparo falha em sistema real e no live).
remount_rw() {
  local mp="$1" opt
  mountpoint -q "$mp" 2>/dev/null || return 0
  opt=$(findmnt -no OPTIONS --target "$mp" 2>/dev/null | head -1)
  case ",$opt," in
  *,ro,*) run mount -o remount,rw "$mp" || return 1 ;;
  esac
  return 0
}

prepare_target() { # ro | rw
  local mode="${1:-rw}"
  local opts="ro"
  [ "$mode" = rw ] && opts="rw"

  if [ "$LIVE" = 1 ]; then
    if ! mountpoint -q "$SYSROOT"; then
      local ja
      ja=$(findmnt -no TARGET --source "$ROOTDEV" 2>/dev/null | head -1)
      if [ -n "$ja" ] && [ "$ja" != "/" ]; then
        # já estava montada (usuário montou na mão, ou tentativa anterior):
        # usa esse ponto e não desmonta no final
        SYSROOT="$ja"
        ESPROOT="$SYSROOT/boot/efi"
        SYSROOT_PREMOUNTED=1
        log "Reaproveitando $ROOTDEV já montado em $SYSROOT"
      else
        mount_once "$SYSROOT" root "$ROOTDEV" "$opts" || return 1
        SYSROOT_PREMOUNTED=0
      fi
    else
      SYSROOT_PREMOUNTED=0
    fi
    mkdir -p "$SYSROOT/boot/efi" 2>/dev/null
    mountpoint -q "$SYSROOT/boot/efi" || mount_once "$SYSROOT/boot/efi" esp "$ESPDEV" "$opts" || return 1
    if [ "$mode" = rw ]; then
      local d
      # a raiz costuma ser montada read-only na detecção: para gravar, remonta rw
      remount_rw "$SYSROOT" || return 1
      remount_rw "$SYSROOT/boot/efi" || return 1
      for d in dev proc sys run; do
        mkdir -p "$SYSROOT/$d" 2>/dev/null
        mount_once "$SYSROOT/$d" bind "/$d" || return 1
      done
      if [ -d /sys/firmware/efi/efivars ]; then
        mount_once "$SYSROOT/sys/firmware/efi/efivars" bind "/sys/firmware/efi/efivars" || true
      fi
    fi
  else
    if ! mountpoint -q /boot/efi 2>/dev/null; then
      mount_once /boot/efi esp "$ESPDEV" "rw" || return 1
      WE_MOUNTED_ESP=1
    fi
  fi
  return 0
}

release_target() {
  local mp
  if [ "$LIVE" = 1 ]; then
    local alvo=("$SYSROOT/sys/firmware/efi/efivars" "$SYSROOT/run" "$SYSROOT/sys" "$SYSROOT/proc" "$SYSROOT/dev" "$SYSROOT/boot/efi" "$SYSROOT")
    if [ "${SYSROOT_PREMOUNTED:-0}" = 1 ]; then
      # raiz e ESP já eram do usuário: só solta os bind de dev/proc/sys/run
      alvo=("$SYSROOT/sys/firmware/efi/efivars" "$SYSROOT/run" "$SYSROOT/sys" "$SYSROOT/proc" "$SYSROOT/dev")
    fi
    for mp in "${alvo[@]}"; do
      mountpoint -q "$mp" 2>/dev/null && umount "$mp" 2>/dev/null
    done
    SYSROOT_PREMOUNTED=0
  else
    if [ "$WE_MOUNTED_ESP" = 1 ]; then
      umount /boot/efi 2>/dev/null
      WE_MOUNTED_ESP=0
    fi
  fi
  ACTIVE_MOUNTS=()
  return 0
}

# ==========================================================================
#                            DIAGNÓSTICO
# ==========================================================================

row() { # status(ok|warn|bad|info), nome, detalhe
  ROWS_STATUS+=("$1")
  ROWS_NAME+=("$2")
  ROWS_DETAIL+=("$3")
  case "$1" in
  bad) WORST=3 ;;
  warn) [ "$WORST" -lt 2 ] && WORST=2 ;;
  ok) [ "$WORST" -lt 1 ] && WORST=1 ;;
  esac
}

status_ok() { printf '%s✔%s' "$C_OK" "$C_0"; }
status_warn() { printf '%s▲%s' "$C_WARN" "$C_0"; }
status_bad() { printf '%s✖%s' "$C_BAD" "$C_0"; }
status_info() { printf '%s•%s' "$C_ACC" "$C_0"; }

# UUID que um atalho grub.cfg da ESP usa para achar a raiz — entende o
# formato antigo (search.fs_uuid) e o novo (search --fs-uuid --set=root).
stub_uuid() {
  local f="$1" u
  u=$(grep -o 'search\.fs_uuid [^ ]*' "$f" 2>/dev/null | awk '{print $2}' | head -1)
  if [ -z "$u" ]; then
    u=$(awk '/--fs-uuid/ {for (i = NF; i > 0; i--) if ($i !~ /^-/) {print $i; exit}}' "$f" 2>/dev/null)
  fi
  printf '%s' "$u"
}

collect_status() {
  ROWS_STATUS=(); ROWS_NAME=(); ROWS_DETAIL=(); WORST=0
  row info "Modo de execução" "$([ "$LIVE" = 1 ] && echo 'live USB (chroot)' || echo 'sistema instalado')"
  row info "Sistema" "$DISTRO_NAME"

  if [ -b "$ROOTDEV" ]; then
    row ok "Partição raiz" "$ROOTDEV • UUID ${ROOTUUID:-???}"
  else
    row bad "Partição raiz" "não detectada"
    return
  fi

  # --- ESP
  local espok=1
  mountpoint -q "$ESPROOT" 2>/dev/null || espok=0
  if [ "$espok" = 1 ]; then
    local freemb
    freemb=$(df --output=avail -BM "$ESPROOT" 2>/dev/null | tail -1 | tr -dc '0-9')
    row ok "Partição EFI (ESP)" "$ESPDEV (${ESPPART:+gpt$ESPPART}) • ${freemb:-?} MB livres"
    [ -n "$freemb" ] && [ "$freemb" -lt 30 ] && row warn "Espaço na ESP" "só ${freemb} MB livres — pouco para atualizações"
  else
    row bad "Partição EFI (ESP)" "$ESPDEV não montada"
  fi

  # --- kernel e initrd
  local k kbase initrd
  k=$(ls -1 "$SYSROOT"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -1)
  if [ -n "$k" ]; then
    kbase=$(basename "$k")
    initrd="$SYSROOT/boot/initrd.img-${kbase#vmlinuz-}"
    if [ -f "$initrd" ]; then
      row ok "Kernel e initrd" "${kbase#vmlinuz-}"
    else
      row bad "Kernel e initrd" "initrd ausente para ${kbase#vmlinuz-}"
    fi
  else
    row bad "Kernel e initrd" "nenhum kernel em /boot"
  fi

  # --- menu
  local cfg="$SYSROOT/boot/grub/grub.cfg" nmenu nuuid
  if [ -f "$cfg" ]; then
    nmenu=$(grep -c '^menuentry' "$cfg" 2>/dev/null || true)
    nuuid=$(grep -c "$ROOTUUID" "$cfg" 2>/dev/null || true)
    if [ "${nmenu:-0}" -gt 0 ] && [ "${nuuid:-0}" -gt 0 ]; then
      row ok "Menu do sistema" "$nmenu entradas • UUID correto"
    elif [ "${nmenu:-0}" -gt 0 ]; then
      row warn "Menu do sistema" "$nmenu entradas, mas sem o UUID atual"
    else
      row bad "Menu do sistema" "sem menuentry em /boot/grub/grub.cfg"
    fi
  else
    row bad "Menu do sistema" "/boot/grub/grub.cfg não existe"
  fi

  # --- sintaxe
  if [ -f "$cfg" ]; then
    if T grub-script-check /boot/grub/grub.cfg >/dev/null 2>&1; then
      row ok "Sintaxe do grub.cfg" "válida"
    else
      row bad "Sintaxe do grub.cfg" "grub-script-check reprovou"
    fi
  fi

  # --- atalhos da ESP
  local total=0 certos=0 f u
  if [ -d "$ESPROOT/EFI" ]; then
    while IFS= read -r f; do
      [ -f "$f" ] || continue
      total=$((total + 1))
      u=$(stub_uuid "$f")
      [ "$u" = "$ROOTUUID" ] && certos=$((certos + 1))
    done < <(find "$ESPROOT/EFI" -maxdepth 2 -name grub.cfg 2>/dev/null)
    if [ "$total" -eq 0 ]; then
      row bad "Atalhos da ESP" "nenhum grub.cfg encontrado em EFI/"
    elif [ "$certos" -eq "$total" ]; then
      row ok "Atalhos da ESP" "$certos/$total apontam para o UUID atual"
    else
      row bad "Atalhos da ESP" "$((total - certos)) de $total apontam para UUID antigo"
    fi
  else
    row bad "Atalhos da ESP" "pasta EFI/ não encontrada"
  fi

  # --- arquivos EFI
  local bid="${BOOTLOADER_ID:-$DEFAULT_BOOTLOADER_ID}"
  if [ -f "$ESPROOT/EFI/$bid/shimx64.efi" ] && [ -f "$ESPROOT/EFI/$bid/grubx64.efi" ]; then
    row ok "Entrada UEFI $bid" "shimx64.efi + grubx64.efi"
  else
    row warn "Entrada UEFI $bid" "arquivos ausentes (serão gravados no reparo)"
  fi
  if [ -f "$ESPROOT/EFI/BOOT/BOOTX64.EFI" ]; then
    row ok "Fallback EFI/BOOT" "BOOTX64.EFI presente"
  else
    row warn "Fallback EFI/BOOT" "BOOTX64.EFI ausente"
  fi

  # --- NVRAM
  if [ -d /sys/firmware/efi ]; then
    local line num order pos=0
    line=$(eb -v | grep -F "\\EFI\\$bid\\shimx64.efi" | head -1)
    num=$(printf '%s' "$line" | sed -n 's/^Boot\([0-9A-F]\{4\}\).*/\1/p')
    order=$(eb | sed -n 's/^BootOrder: //p')
    local first="${order%%,*}"
    if [ -n "$num" ]; then
      [ "$first" = "$num" ] && pos=1
      if [ "$pos" = 1 ]; then
        row ok "Entrada na NVRAM" "Boot$num • 1º na ordem de boot"
      else
        row warn "Entrada na NVRAM" "Boot$num existe, mas não é a 1ª opção"
      fi
    else
      row warn "Entrada na NVRAM" "nenhuma entrada para EFI/$bid"
    fi
  else
    row info "NVRAM" "sistema sem UEFI (boot legado)"
  fi

  # --- fstab
  local fsuuid espfstab
  fsuuid=$(awk '$2=="/" && $1 ~ /^UUID=/ {sub("UUID=","",$1); print $1; exit}' "$SYSROOT/etc/fstab" 2>/dev/null)
  if [ -z "$fsuuid" ]; then
    row warn "/etc/fstab" "linha da raiz não usa UUID"
  elif [ "$fsuuid" = "$ROOTUUID" ]; then
    row ok "/etc/fstab" "raiz aponta para o UUID atual"
  else
    row bad "/etc/fstab" "raiz aponta para UUID antigo ($fsuuid)"
  fi
  espfstab=$(awk '$2=="/boot/efi" && $1 ~ /^UUID=/ {sub("UUID=","",$1); print $1; exit}' "$SYSROOT/etc/fstab" 2>/dev/null)
  if [ -n "$espfstab" ] && [ -n "$ESPUUID" ] && [ "$espfstab" != "$ESPUUID" ]; then
    row warn "/etc/fstab (ESP)" "UUID $espfstab difere do atual $ESPUUID"
  fi
}

# -------------------------------------------------------------- relatório --
report_text() { # arquivo destino
  local out="$1"
  {
    echo "════════════════════════════════════════════════════════════════"
    echo "  KDu9 • Resgate do GRUB — Diagnóstico"
    echo "  $(date '+%d/%m/%Y %H:%M:%S')   •   $DISTRO_NAME"
    echo "════════════════════════════════════════════════════════════════"
    echo
    printf '  %-3s %-26s %s\n' "" "VERIFICAÇÃO" "SITUAÇÃO"
    echo "  ──────────────────────────────────────────────────────────────"
    local i sym
    for i in "${!ROWS_STATUS[@]}"; do
      case "${ROWS_STATUS[$i]}" in
      ok) sym="✅" ;;
      warn) sym="⚠️ " ;;
      bad) sym="❌" ;;
      *) sym="ℹ️ " ;;
      esac
      printf '  %-7s %-26s %s\n' "$sym" "${ROWS_NAME[$i]}" "${ROWS_DETAIL[$i]}"
    done
    echo
    if [ "$WORST" = 3 ]; then
      echo "  RESULTADO: existem FALHAS no boot. Use a opção «Consertar agora»."
    elif [ "$WORST" = 2 ]; then
      echo "  RESULTADO: o sistema deve iniciar, mas há avisos."
    else
      echo "  RESULTADO: boot consistente. Nenhum problema detectado."
    fi
    echo
    echo "  Disco        : ${DISK:-?}"
    echo "  Raiz         : $ROOTDEV   UUID $ROOTUUID"
    echo "  ESP          : $ESPDEV   UUID $ESPUUID   (gpt$ESPPART)"
    echo "  Log          : ${LOG:-—}"
    echo
    [ -f "$SYSROOT/etc/fstab" ] && grep -vE '^\s*#' "$SYSROOT/etc/fstab" | grep -v '^\s*$' | sed 's/^/  fstab: /'
  } >"$out"
}

render_status_terminal() {
  local i
  printf '\n  %s%-3s %-26s %s%s\n' "$C_B" "" "VERIFICAÇÃO" "SITUAÇÃO" "$C_0"
  printf '  %s──────────────────────────────────────────────────────────────%s\n' "$C_DIM" "$C_0"
  for i in "${!ROWS_STATUS[@]}"; do
    local sym
    case "${ROWS_STATUS[$i]}" in
    ok) sym=$(status_ok) ;;
    warn) sym=$(status_warn) ;;
    bad) sym=$(status_bad) ;;
    *) sym=$(status_info) ;;
    esac
    printf '  %b  %-26s %s\n' "$sym" "${ROWS_NAME[$i]}" "${ROWS_DETAIL[$i]}"
  done
  printf '\n'
}

overall_markup() {
  if [ "$WORST" = 3 ]; then
    printf '<span foreground="#f85149"><b>%s</b></span>' "$(esc "✖  Existem falhas no boot — use «Consertar agora»")"
  elif [ "$WORST" = 2 ]; then
    printf '<span foreground="#d29922"><b>%s</b></span>' "$(esc "▲  Tudo funcional, mas há avisos")"
  else
    printf '<span foreground="#3fb950"><b>%s</b></span>' "$(esc "✔  Boot consistente — nenhum problema detectado")"
  fi
}

# ==========================================================================
#                              AÇÕES
# ==========================================================================

backup_dir_path() {
  local base="$BKP_DIR"
  mkdir -p "$base" 2>/dev/null
  # live USB / mídia read-only: cai para uma pasta gravável e avisa no LEIA-ME
  if [ ! -w "$base" ]; then
    base="${TMPDIR:-/tmp}/kdu9-grub-backups"
    mkdir -p "$base" 2>/dev/null
  fi
  [ -w "$base" ] || base="$SYSROOT/root"
  printf '%s/grub-rescue-%s' "$base" "$1"
}

find_backup_mount() { # → BKP_MP (monta se preciso)
  BKP_MP=""
  local dev mp
  dev=$(blkid -L "$BACKUP_LABEL" 2>/dev/null | head -1)
  [ -z "$dev" ] && return 1
  mp=$(findmnt -n -o TARGET -S "$dev" 2>/dev/null | head -1)
  if [ -z "$mp" ]; then
    mkdir -p "$BKP_MNT"
    if mount "$dev" "$BKP_MNT" 2>/dev/null; then
      mp="$BKP_MNT"
      WE_MOUNTED_BKP=1
    else
      return 1
    fi
  fi
  BKP_MP="$mp"
  return 0
}

release_backup() {
  if [ "$WE_MOUNTED_BKP" = 1 ]; then
    umount "$BKP_MNT" 2>/dev/null
    WE_MOUNTED_BKP=0
  fi
}

do_backup() { # [timestamp]
  local ts="${1:-$(now_ts)}"
  if [ "$DRY" = 1 ]; then
    log "(dry-run) criaria o backup em $(backup_dir_path "$ts")"
    LAST_BACKUP="$(backup_dir_path "$ts")"
    return 0
  fi
  local dir; dir="$(backup_dir_path "$ts")"
  LAST_BACKUP="$dir"
  log "Backup em $dir"
  mkdir -p "$dir/esp" || return 1

  [ -f "$SYSROOT/boot/grub/grub.cfg" ] && cp -a "$SYSROOT/boot/grub/grub.cfg" "$dir/boot-grub.cfg"
  [ -f "$SYSROOT/etc/fstab" ] && cp -a "$SYSROOT/etc/fstab" "$dir/fstab"
  [ -f "$SYSROOT/etc/default/grub" ] && cp -a "$SYSROOT/etc/default/grub" "$dir/default-grub"
  [ -f "$SYSROOT/boot/efi/EFI/BOOT/grub.cfg" ] && cp -a "$SYSROOT/boot/efi/EFI/BOOT/grub.cfg" "$dir/EFI-BOOT-grub.cfg"

  # árvore completa dos atalhos da ESP
  if [ -d "$ESPROOT/EFI" ]; then
    local f rel
    while IFS= read -r f; do
      [ -f "$f" ] || continue
      rel="${f#"$ESPROOT"/}"
      mkdir -p "$dir/esp/$(dirname "$rel")"
      cp -a "$f" "$dir/esp/$rel" 2>/dev/null
    done < <(find "$ESPROOT/EFI" -maxdepth 2 -name '*.cfg' 2>/dev/null)
    # pacote completo (seguro e pequeno: ~20 MB)
    tar czf "$dir/ESP-completa.tar.gz" -C "$ESPROOT" EFI >/dev/null 2>&1 || true
  fi

  eb -v >"$dir/efibootmgr.txt" 2>/dev/null || true
  lsblk -f >"$dir/lsblk.txt" 2>/dev/null || true
  blkid >"$dir/blkid.txt" 2>/dev/null || true
  ls -l "$SYSROOT"/boot/vmlinuz-* "$SYSROOT"/boot/initrd.img-* >"$dir/kernels.txt" 2>/dev/null || true

  cat >"$dir/LEIA-ME.txt" <<EOF
Backup do GRUB — KDu9
Data.......: $(date '+%d/%m/%Y %H:%M:%S')
Sistema....: $DISTRO_NAME
Raiz.......: $ROOTDEV  UUID $ROOTUUID
ESP........: $ESPDEV  UUID $ESPUUID
Disco......: $DISK
Modo.......: $([ "$LIVE" = 1 ] && echo 'live USB' || echo 'sistema instalado')

Conteúdo:
  boot-grub.cfg        menu do sistema (/boot/grub/grub.cfg)
  esp/EFI/...          atalhos de boot da ESP
  ESP-completa.tar.gz  cópia integral da pasta EFI
  efibootmgr.txt       entradas de boot do firmware
  fstab, default-grub, lsblk, blkid, kernels

Para restaurar: use o próprio KDu9-Grub-Rescue → «Restaurar backup».
EOF

  # o usuário do desktop precisa LER e gerenciar a pasta (antes ficava 700 em /root)
  local duid="${PKEXEC_UID:-${SUDO_UID:-}}"
  [ -n "$duid" ] && chown -R "$duid:$duid" "$dir" 2>/dev/null
  chmod -R a+rX "$dir" 2>/dev/null || true

  # cópia espelhada na partição de backup (sobrevive a reinstalação)
  BKP_COPIED=""
  if find_backup_mount; then
    local bdir="$BKP_MP/GRUB-Rescue/backups/$ts"
    mkdir -p "$bdir" 2>/dev/null
    if cp -a "$dir/." "$bdir/" 2>/dev/null; then
      log "Cópia do backup em $bdir"
      BKP_COPIED="$bdir"
      cp -a "$LOG" "$bdir/kdu9-grub-rescue.log" 2>/dev/null
      printf '%s\n' "$ts" >"$BKP_MP/GRUB-Rescue/ultimo-backup.txt" 2>/dev/null
    fi
    release_backup
  fi
  return 0
}

write_esp_stub() { # arquivo
  local f="$1"
  # Sem "hd0,gptN": o hint quebra quando o disco muda de ordem (NVMe/SATA/USB).
  # search sem hint varre todos os discos e acha o UUID em qualquer máquina.
  cat >"$f" <<EOF
search --no-floppy --fs-uuid --set=root ${ROOTUUID}
set prefix=(\$root)'/boot/grub'
configfile \$prefix/grub.cfg
EOF
}

fix_stubs() {
  local total=0 fixed=0 skipped=0 f size u
  [ -d "$ESPROOT/EFI" ] || return 0
  if [ "$DRY" = 1 ]; then
    log "(dry-run) corrigiria os atalhos grub.cfg da ESP"
    return 0
  fi
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    total=$((total + 1))
    u=$(grep -o 'search.fs_uuid [^ ]*' "$f" 2>/dev/null | awk '{print $2}' | head -1)
    size=$(stat -c%s "$f" 2>/dev/null || echo 0)
    if [ -n "$u" ] && [ "$u" = "$ROOTUUID" ] && [ "$size" -lt 4096 ]; then
      continue
    fi
    if [ "$size" -gt 4096 ]; then
      log "Ignorando $f (configuração grande, ${size} bytes)"
      skipped=$((skipped + 1))
      continue
    fi
    write_esp_stub "$f" && fixed=$((fixed + 1))
    log "Atalho corrigido: $f"
  done < <(find "$ESPROOT/EFI" -maxdepth 2 -name grub.cfg 2>/dev/null)

  # garante o atalho do fallback
  if [ -f "$ESPROOT/EFI/BOOT/BOOTX64.EFI" ] && [ ! -f "$ESPROOT/EFI/BOOT/grub.cfg" ]; then
    write_esp_stub "$ESPROOT/EFI/BOOT/grub.cfg" && fixed=$((fixed + 1))
  fi
  log "Atalhos: $total encontrados, $fixed corrigidos, $skipped ignorados"
  return 0
}

fix_fstab() {
  local f="$SYSROOT/etc/fstab" cur
  [ -f "$f" ] || return 0
  [ -n "$ROOTUUID" ] || return 0
  if [ "$DRY" = 1 ]; then
    log "(dry-run) conferiria os UUIDs do /etc/fstab"
    return 0
  fi

  # Raiz: aceita QUALQUER formato (UUID=, /dev/sdX, LABEL=, PARTUUID=) e
  # regrava com o UUID real. Era aqui que o instalador em modo manual deixava
  # o boot quebrado: fstab com /dev/sdaX ou UUID de outra máquina.
  cur=$(awk '$2=="/" && $1 !~ /^#/ {print $1; exit}' "$f")
  if [ -n "$cur" ] && [ "$cur" != "UUID=$ROOTUUID" ]; then
    log "fstab: raiz $cur → UUID=$ROOTUUID"
    cp -a "$f" "$f.kdu9bak" 2>/dev/null
    awk -v new="UUID=$ROOTUUID" '
      /^[[:space:]]*#/ {print; next}
      $2=="/" {sub(/[^[:space:]]+/, new); print; next}
      {print}' "$f" >"$f.new" && mv "$f.new" "$f"
  fi

  # ESP: mesma coisa — no live também, porque aqui editamos o fstab DO SISTEMA
  # MONTADO ($SYSROOT/etc/fstab), nunca o fstab do pendrive.
  if [ -n "$ESPUUID" ]; then
    cur=$(awk '$2 ~ /^\/boot\/efi\/?$/ && $1 !~ /^#/ {print $1; exit}' "$f")
    if [ -n "$cur" ] && [ "$cur" != "UUID=$ESPUUID" ]; then
      log "fstab: ESP $cur → UUID=$ESPUUID"
      awk -v new="UUID=$ESPUUID" '
        /^[[:space:]]*#/ {print; next}
        $2 ~ /^\/boot\/efi\/?$/ {sub(/[^[:space:]]+/, new); print; next}
        {print}' "$f" >"$f.new" && mv "$f.new" "$f"
    fi
  fi
  return 0
}

ensure_nvram() {
  [ -d /sys/firmware/efi ] || { log "Sem UEFI — pulando NVRAM"; return 0; }
  [ -n "$ESPDEV" ] && [ "$ESPPART" -ge 1 ] || { log "Partição ESP desconhecida — pulando NVRAM"; return 0; }

  local bid="${BOOTLOADER_ID:-$DEFAULT_BOOTLOADER_ID}"
  # Só cria entrada para um arquivo que existe de verdade na ESP
  local loader="" l
  for l in "EFI/$bid/shimx64.efi" "EFI/$bid/grubx64.efi" "EFI/BOOT/BOOTX64.EFI"; do
    [ -f "$ESPROOT/$l" ] && { loader="$l"; break; }
  done
  [ -z "$loader" ] && { log "Nenhum carregador EFI na ESP — NVRAM não alterada"; return 1; }
  local path="\\${loader//\//\\}"
  local num line order first rest e
  line=$(eb -v | grep -F "$path" | head -1)
  num=$(printf '%s' "$line" | sed -n 's/^Boot\([0-9A-F]\{4\}\).*/\1/p')

  if [ -z "$num" ]; then
    log "Criando entrada NVRAM «$DISTRO_NAME» → $path"
    eb_run -c -d "$DISK" -p "$ESPPART" -L "$DISTRO_NAME" -l "$path" || return 1
    line=$(eb -v | grep -F "$path" | head -1)
    num=$(printf '%s' "$line" | sed -n 's/^Boot\([0-9A-F]\{4\}\).*/\1/p')
  fi
  [ -z "$num" ] && { log "Não consegui criar a entrada NVRAM"; return 1; }

  order=$(eb | sed -n 's/^BootOrder: //p')
  first="${order%%,*}"
  if [ "$first" != "$num" ]; then
    rest=""
    local IFS=','
    for e in $order; do
      [ "$e" = "$num" ] && continue
      rest+="${rest:+,}$e"
    done
    unset IFS
    log "Reordenando boot: $num${rest:+,$rest}"
    eb_run -o "$num${rest:+,$rest}" || return 1
  fi
  return 0
}

has_bios_grub() {
  [ -n "$DISK" ] || return 1
  lsblk -no PARTTYPENAME "$DISK" 2>/dev/null | grep -qi 'BIOS boot'
}

do_repair() {
  local ts; ts=$(now_ts)
  progress_init "Reparando o GRUB • $DISTRO_NAME" 10

  progress_step "1/10 • Backup de segurança"
  if ! do_backup "$ts"; then
    progress_finish "Falhou no backup"
    LAST_ERR="Não foi possível criar o backup."
    return 1
  fi

  progress_step "2/10 • Conferindo UUIDs do /etc/fstab"
  fix_fstab

  progress_step "3/10 • Regenerando o menu (update-grub)"
  if ! T update-grub; then
    progress_finish "update-grub falhou"
    LAST_ERR="update-grub falhou. Veja o log."
    return 1
  fi

  progress_step "4/10 • Validando a sintaxe do grub.cfg"
  if ! T grub-script-check /boot/grub/grub.cfg; then
    log "AVISO: grub-script-check reprovou (seguindo mesmo assim)"
  fi

  progress_step "5/10 • Gravando o GRUB na ESP (entrada $DEFAULT_BOOTLOADER_ID)"
  T grub-install --target=x86_64-efi --efi-directory=/boot/efi \
    --bootloader-id="${BOOTLOADER_ID:-$DEFAULT_BOOTLOADER_ID}" --recheck || log "AVISO: grub-install principal falhou"

  progress_step "6/10 • Gravando o fallback EFI/BOOT (--removable)"
  T grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --recheck ||
    log "AVISO: grub-install --removable falhou"

  progress_step "7/10 • Gravando o GRUB legado (i386-pc)"
  if has_bios_grub && T test -d /usr/lib/grub/i386-pc; then
    T grub-install --target=i386-pc "$DISK" --recheck || log "AVISO: grub-install i386-pc falhou"
  elif has_bios_grub; then
    log "Partição bios_grub existe, mas faltam os módulos i386-pc — legado ignorado"
  else
    log "Sem partição bios_grub em ${DISK:-?} — legado ignorado (normal em UEFI puro)"
  fi

  progress_step "8/10 • Corrigindo os atalhos de boot da ESP"
  fix_stubs

  progress_step "9/10 • Ajustando a ordem de boot do firmware"
  ensure_nvram || log "AVISO: não consegui ajustar a NVRAM"

  progress_step "10/10 • Verificação final"
  collect_status

  if [ "$WORST" = 3 ]; then
    progress_finish "Reparo concluído com pendências"
  else
    progress_finish "Reparo concluído com sucesso"
  fi
  return 0
}

# ------------------------------------------------------------- restaurar ---
list_backups() { # não desmonta a partição de backup (quem chama libera)
  local d
  for d in "$BKP_DIR"/grub-rescue-*; do
    [ -d "$d" ] && printf '%s|%s|%s\n' "$d" "$(basename "$d" | sed 's/grub-rescue-//')" "pasta do script"
  done
  for d in "$SYSROOT"/root/grub-rescue-*; do
    [ -d "$d" ] && printf '%s|%s|%s\n' "$d" "$(basename "$d" | sed 's/grub-rescue-//')" "local (antigo /root)"
  done
  if find_backup_mount; then
    for d in "$BKP_MP"/GRUB-Rescue/backups/*; do
      [ -d "$d" ] && printf '%s|%s|%s\n' "$d" "$(basename "$d")" "partição $BACKUP_LABEL"
    done
  fi
}

do_restore() {
  local specs=() line dir ts origem
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    dir="${line%%|*}"; line="${line#*|}"
    ts="${line%%|*}"; origem="${line#*|}"
    specs+=("$dir|$ts|$origem")
  done < <(list_backups)

  if [ "${#specs[@]}" -eq 0 ]; then
    release_backup
    ui_msg "Restaurar backup" "Nenhum backup encontrado.\n\nOs backups ficam em <tt>$BKP_DIR</tt> e na partição $BACKUP_LABEL." dialog-information
    return 1
  fi
  if ! ui_menu "Restaurar backup" \
    "Escolha o backup a restaurar.\nOs arquivos atuais serão copiados para um backup novo antes." \
    "${specs[@]}"; then
    release_backup
    return 1
  fi
  local chosen="$MENU_ID"

  if ! ui_yesno "Confirmar restauração" "Restaurar os arquivos de <b>$(esc "$(basename "$chosen")")</b>?\n\nDepois disso o GRUB será regravado na ESP."; then
    release_backup
    return 1
  fi

  # guarda a cópia escolhida em área temporária (a partição pode ser desmontada
  # no backup automático seguinte)
  local work="$TMPD/restore"
  rm -rf "$work"; mkdir -p "$work"
  [ -f "$chosen/boot-grub.cfg" ] && cp -a "$chosen/boot-grub.cfg" "$work/"
  [ -d "$chosen/esp" ] && cp -a "$chosen/esp" "$work/"
  release_backup

  do_backup >/dev/null 2>&1

  local f rel
  if [ -f "$work/boot-grub.cfg" ]; then
    cp -a "$work/boot-grub.cfg" "$SYSROOT/boot/grub/grub.cfg"
  fi
  if [ -d "$work/esp" ]; then
    while IFS= read -r f; do
      rel="${f#"$work/esp/"}"
      mkdir -p "$ESPROOT/$(dirname "$rel")"
      cp -a "$f" "$ESPROOT/$rel"
    done < <(find "$work/esp" -type f 2>/dev/null)
  fi
  ui_msg "Restauração" "Arquivos restaurados.\n\nAgora vou regravar o GRUB para o sistema voltar a iniciar." dialog-information
  do_repair
  return 0
}

# ------------------------------------------------------------ utilidades ---
cleanup_nvram() {
  [ -d /sys/firmware/efi ] || { ui_msg "NVRAM" "Este sistema não usa UEFI."; return 1; }

  local specs=() num path label full
  while IFS= read -r full; do
    num=$(printf '%s' "$full" | sed -n 's/^Boot\([0-9A-F]\{4\}\).*/\1/p')
    path=$(printf '%s' "$full" | sed -n 's#.*File(\([^)]*\)).*#\1#p')
    [ -z "$path" ] && continue
    label=$(printf '%s' "$full" | sed -n 's/^Boot[0-9A-F]\{4\}\*\{0,1\} \(.*\)\t.*/\1/p')
    # caminho real do arquivo na ESP (sem barras duplicadas — antes
    # entradas VÁLIDAS do Windows apareciam como órfãs)
    local rel="${path//\\//}"
    rel="${rel#/}"
    local real="$ESPROOT/$rel"
    if ! find "$ESPROOT" -ipath "$real" -print -quit 2>/dev/null | grep -q .; then
      specs+=("$num|Boot$num — ${label:-sem nome}|$path (arquivo não existe)")
    fi
  done < <(eb -v | grep -E '^Boot[0-9A-F]{4}\*' | grep -F 'File(')

  if [ "${#specs[@]}" -eq 0 ]; then
    ui_msg "NVRAM" "Nenhuma entrada órfã encontrada. Tudo limpo. ✔" dialog-information
    return 0
  fi
  ui_menu "Limpar entradas órfãs" \
    "Estas entradas apontam para arquivos que <b>não existem</b> na ESP e só atrapalham o boot:" \
    "${specs[@]}" || return 1
  local num2="${MENU_ID}"
  ui_yesno "Apagar entrada" "Apagar a entrada Boot$num2 do firmware?\n\nEssa ação não afeta o sistema instalado." || return 1
  eb_run -b "$num2" -B
  ui_msg "NVRAM" "Entrada Boot$num2 removida." dialog-information
  return 0
}

activate_swap() {
  local f="$SYSROOT/etc/fstab" dev uuid
  dev=$(lsblk -pno NAME,FSTYPE | awk '$2=="swap"{print $1}' | head -1)
  [ -z "$dev" ] && { ui_msg "Swap" "Nenhuma partição swap encontrada."; return 1; }
  uuid=$(blkid -s UUID -o value "$dev")
  if grep -q "$uuid" "$f" 2>/dev/null; then
    ui_msg "Swap" "A swap <b>$dev</b> já está no /etc/fstab. ✔" dialog-information
    return 0
  fi
  ui_yesno "Ativar swap" "Adicionar a swap <b>$dev</b> (UUID $uuid) ao /etc/fstab?" || return 1
  if [ "$DRY" = 1 ]; then
    log "(dry-run) adicionaria UUID=$uuid ao /etc/fstab"
    return 0
  fi
  cp -a "$f" "$f.kdu9bak" 2>/dev/null
  printf '\n# swap — adicionada pelo KDu9-Grub-Rescue\nUUID=%s  none  swap  sw  0  0\n' "$uuid" >>"$f"
  run swapon "$dev" || true
  ui_msg "Swap" "Swap ativada e registrada no /etc/fstab. ✔" dialog-information
  return 0
}

# ==========================================================================
#                              AUTOTESTE
# ==========================================================================

flow_selftest() {
  local fails=0 warns=0
  _st() { # nível, nome, detalhe
    case "$1" in
    ok) printf '  ✅  %-26s %s\n' "$2" "$3" ;;
    warn) printf '  ⚠️   %-26s %s\n' "$2" "$3"; warns=$((warns + 1)) ;;
    bad) printf '  ❌  %-26s %s\n' "$2" "$3"; fails=$((fails + 1)) ;;
    esac
  }
  printf '\n════════════════════════════════════════════════════════════════\n'
  printf '  KDu9 • Resgate do GRUB — Autoteste  v%s\n' "$APP_VERSION"
  printf '  %s\n' "$(date '+%d/%m/%Y %H:%M:%S')"
  printf '════════════════════════════════════════════════════════════════\n'

  if [ "${BASH_VERSINFO[0]}" -ge 4 ]; then
    _st ok "Interpretador" "bash ${BASH_VERSION%%-*}"
  else
    _st bad "Interpretador" "precisa de bash 4 ou superior"
  fi

  local t
  for t in blkid lsblk findmnt mount umount mktemp awk sed grep; do
    cmd_exists "$t" && _st ok "$t" "presente" || _st bad "Comando $t" "AUSENTE"
  done
  for t in grub-install grub-script-check; do
    cmd_exists "$t" && _st ok "$t" "presente" || _st bad "Comando $t" "AUSENTE"
  done
  if cmd_exists update-grub; then
    _st ok "update-grub" "presente"
  elif cmd_exists grub-mkconfig; then
    _st ok "grub-mkconfig" "presente (update-grub é atalho)"
  else
    _st bad "update-grub" "AUSENTE"
  fi
  if [ -d /sys/firmware/efi ]; then
    cmd_exists efibootmgr && _st ok "efibootmgr" "presente (UEFI)" || _st bad "efibootmgr" "AUSENTE em sistema UEFI"
  else
    _st ok "Firmware" "modo legado (sem NVRAM)"
  fi
  if [ "$LIVE" = 1 ]; then
    cmd_exists chroot && _st ok "chroot" "presente (modo live)" || _st bad "chroot" "AUSENTE"
  fi
  cmd_exists yad && _st ok "Interface yad" "$(yad --version 2>/dev/null | head -1)" || _st warn "Interface yad" "ausente — só modo texto"
  [ -d "$SELF_DIR/themes/KDu9Royal" ] &&
    _st ok "Tema escuro" "KDu9Royal" || _st warn "Tema escuro" "KDu9Royal ausente — usa o tema do sistema"

  mkdir -p "$BKP_DIR" 2>/dev/null
  if [ -w "$BKP_DIR" ]; then
    _st ok "Pasta de backups" "$BKP_DIR"
  else
    _st bad "Pasta de backups" "$BKP_DIR sem permissão de escrita"
  fi
  local dpath
  if dpath=$(doc_path); then _st ok "Documentação" "$dpath"; else _st warn "Documentação" "guia não encontrado"; fi

  printf '\n'
  if [ "$fails" -gt 0 ]; then
    printf '  ❌  RESULTADO: %d falha(s), %d aviso(s). Corrija antes de usar.\n' "$fails" "$warns"
    return 3
  fi
  printf '  ✅  RESULTADO: %d aviso(s). Ferramenta pronta para uso.\n' "$warns"
  return 0
}

# ==========================================================================
#                              FLUXOS
# ==========================================================================

flow_diag() {
  if ! detect_all; then
    ui_error "Detecção" "Não consegui localizar o sistema instalado.\n\nUse --root /dev/sdXN e --esp /dev/sdXN para indicar as partições."
    return 1
  fi
  prepare_target ro || { release_target; ui_error "Diagnóstico" "Falha ao montar as partições."; return 1; }
  collect_status
  local rep="$TMPD/diagnostico.txt"
  report_text "$rep"
  if [ "$BATCH" = 1 ]; then
    cat "$rep"
  else
    ui_textfile "Diagnóstico • $DISTRO_NAME" "$rep"
  fi
  release_target
  return 0
}

flow_backup() {
  if ! detect_all; then
    ui_error "Detecção" "Não consegui localizar o sistema instalado.\n\nUse --root /dev/sdXN e --esp /dev/sdXN para indicar as partições."
    return 1
  fi
  prepare_target rw || { release_target; ui_error "Backup" "Falha ao montar as partições."; return 1; }
  progress_init "Criando backup do GRUB" 1
  progress_step "Copiando arquivos de boot e da ESP"
  do_backup
  local brc=$?
  if [ "$brc" -ne 0 ]; then
    progress_finish "Falhou ao gravar o backup"
    ui_error "Backup" "Não consegui gravar o backup.\n\nDestino: $BKP_DIR\nVeja o log: $LOG"
    release_target
    return 1
  fi
  progress_finish "Backup concluído"
  local msg="Backup criado em:\n\n<b>$(esc "$LAST_BACKUP")</b>"
  [ -n "$BKP_COPIED" ] && msg="$msg\n\nCópia extra: $(esc "$BKP_COPIED")"
  if [ "$BATCH" = 1 ]; then
    printf 'Backup criado em: %s\n' "$LAST_BACKUP"
    [ -n "$BKP_COPIED" ] && printf 'Cópia extra em: %s\n' "$BKP_COPIED"
  else
    ui_msg "Backup concluído" "$msg" dialog-information
  fi
  release_target
  return 0
}

flow_repair() {
  detect_all || return 1

  local resumo="
<b>Disco:</b> ${DISK:-?}
<b>Raiz:</b> $ROOTDEV • <tt>$ROOTUUID</tt>
<b>ESP:</b> $ESPDEV • <tt>$ESPUUID</tt>
<b>Modo:</b> $([ "$LIVE" = 1 ] && echo 'live USB (chroot)' || echo 'sistema instalado')

Será feito <b>backup automático</b> e depois:
  • update-grub
  • grub-install na ESP (entrada <b>$DEFAULT_BOOTLOADER_ID</b>)
  • grub-install --removable (fallback EFI/BOOT)
  • grub-install legado (se houver bios_grub)
  • correção dos atalhos da ESP
  • ajuste da ordem de boot na NVRAM"
  ui_yesno "Reparar o GRUB agora?" "$resumo" || return 1

  prepare_target rw || { release_target; ui_error "Reparo" "Falha ao montar as partições."; return 1; }

  do_repair
  local rc=$?

  local rep="$TMPD/reparo.txt"
  report_text "$rep"
  if [ "$BATCH" = 1 ]; then
    cat "$rep"
  else
    ui_textfile "Reparo concluído • $DISTRO_NAME" "$rep"
  fi
  release_target
  [ "$WORST" = 3 ] && return 3
  return "$rc"
}

rescue_instructions() {
  local k base
  k=$(ls -1 "$SYSROOT"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -1)
  base="${k##*/vmlinuz-}"
  [ -z "$base" ] && base="KERNEL"
  local file="$TMPD/receita.txt"
  cat >"$file" <<EOF
════════════════════════════════════════════════════════════════
  KDu9 • Se o sistema cair no prompt  grub>
════════════════════════════════════════════════════════════════

  Raiz do sistema : $ROOTDEV
  UUID da raiz    : $ROOTUUID
  Kernel atual    : $base

────────────────────────────────────────────────────────────────
1) BOOT MANUAL IMEDIATO (não precisa de pendrive)
   No prompt  grub>  digite uma linha por vez:

   insmod part_gpt
   insmod part_msdos
   insmod ext2
   search --no-floppy --fs-uuid --set=root $ROOTUUID
   configfile /boot/grub/grub.cfg

   Se "search" reclamar, ache a partição na mão:

   ls
   set root=(hd0,gpt$PARTN)
   configfile /boot/grub/grub.cfg

   Se o menu não abrir, inicialize direto:

   linux /boot/vmlinuz-$base root=UUID=$ROOTUUID ro quiet splash
   initrd /boot/initrd.img-$base
   boot

────────────────────────────────────────────────────────────────
2) CONSERTO DEFINITIVO (com o live USB)
   Dê boot pelo pendrive, abra o terminal e rode:

   sudo $SELF_DIR/KDu9-Grub-Rescue.sh --repair --yes
   sudo $SELF_DIR/KDu9-Grub-Rescue.sh --diag

   Ou, se o script estiver só no pendrive / partição de backup:

   sudo /media/*/KDu9-Bkp/KDu9-Grub-Rescue.sh --repair --yes

   O script monta tudo, faz backup, regrava o GRUB e confere.
   Sai com 0 = boot ok, 2 = avisos, 3 = ainda há falhas.

────────────────────────────────────────────────────────────────
3) O QUE ELE FAZ POR BAIXO DOS PANOS

   mount $ROOTDEV /mnt/kdu9-rescue
   mount $ESPDEV /mnt/kdu9-rescue/boot/efi
   mount --bind /dev  /mnt/kdu9-rescue/dev     (idem proc, sys, run)
   mount --bind /sys/firmware/efi/efivars /mnt/kdu9-rescue/sys/firmware/efi/efivars
   chroot /mnt/kdu9-rescue update-grub
   chroot /mnt/kdu9-rescue grub-install --target=x86_64-efi \\
          --efi-directory=/boot/efi --bootloader-id=$DEFAULT_BOOTLOADER_ID --recheck
   chroot /mnt/kdu9-rescue grub-install --target=x86_64-efi \\
          --efi-directory=/boot/efi --removable --recheck
   chroot /mnt/kdu9-rescue grub-install --target=i386-pc $DISK --recheck
   (e reescreve os grub.cfg da ESP com o UUID $ROOTUUID)

────────────────────────────────────────────────────────────────
4) SE O UUID DA RAIZ MUDAR
   Reinstale ou formate a raiz? O UUID muda e o script detecta
   sozinho na próxima execução. Não precisa editar nada à mão.

  Documentação completa:
  $DOC
════════════════════════════════════════════════════════════════
EOF

  if [ "$MODE" = "cli" ]; then
    cat "$file"
    return 0
  fi
  case "$UI" in
  yad)
    local out
    out=$(yad --text-info --title="Receita de emergência • grub>" --filename="$file" \
      --width=900 --height=640 --fontname="Monospace 10" --wrap --center --skip-taskbar \
      --button="Copiar!gtk-copy:2" --button="Salvar...!gtk-save:3" --button="Fechar!gtk-close:0" 2>/dev/null)
    case $? in
    2)
      if cmd_exists wl-copy && [ -n "${WAYLAND_DISPLAY:-}" ]; then
        wl-copy <"$file" 2>/dev/null && ui_msg "Copiado" "A receita foi copiada para a área de transferência. ✔"
      elif cmd_exists xclip; then
        xclip -selection clipboard <"$file" 2>/dev/null && ui_msg "Copiado" "A receita foi copiada para a área de transferência. ✔"
      fi
      ;;
    3)
      local dest
      dest=$(yad --file --save --title="Salvar receita" --filename="receita-grub.txt" --center 2>/dev/null)
      [ -n "$dest" ] && cp -f "$file" "$dest" && ui_msg "Salvo" "Receita salva em:\n<b>$(esc "$dest")</b>"
      ;;
    esac
    ;;
  *)
    ui_textfile "Receita de emergência" "$file"
    ;;
  esac
  return 0
}

show_backups_folder() {
  local prim="$BKP_DIR"
  mkdir -p "$prim" 2>/dev/null
  local dirs=() d rc=0
  for d in "$prim"/grub-rescue-*; do
    [ -d "$d" ] && dirs+=("$d")
  done
  for d in "$SYSROOT"/root/grub-rescue-*; do
    [ -d "$d" ] && dirs+=("$d")
  done
  if find_backup_mount; then
    for d in "$BKP_MP"/GRUB-Rescue/backups/*; do
      [ -d "$d" ] && dirs+=("$d")
    done
  fi

  # ------------------------------------------------------- nenhum backup ---
  if [ "${#dirs[@]}" -eq 0 ]; then
    if [ "$UI" = yad ]; then
      yad --title="Backups • $DISTRO_NAME" --window-icon="$ICON" --image=dialog-warning \
        --text-align=center --width=660 --center --skip-taskbar \
        --text="<span size='x-large' foreground='#4169E1'><b>🗄️  Backups do GRUB</b></span>\n\n<span foreground='#d29922'><b>⚠️  Nenhum backup criado ainda.</b></span>\n\nUse o botão <b>Backup</b> do painel principal antes de consertar.\n\n<span foreground='#58a6ff'><b>📁 Abaixo segue lista de Backups existentes em:</b></span>\n<tt>$(esc "$prim")</tt>\n<span foreground='#8b949e'>(pasta vazia)</span>\n\n<span foreground='#3fb950'>✅  A pasta fica fora de /root — o gerenciador de arquivos abre normalmente.</span>" \
        --button="Fechar!gtk-close:0" >/dev/null 2>&1
    else
      clear
      printf '%s🗄️  Backups do GRUB%s\n' "$C_TITLE" "$C_0"
      printf '%s⚠️  Nenhum backup criado ainda.%s\n' "$C_WARN" "$C_0"
      printf '📁 Abaixo segue lista de Backups existentes em:\n  %s\n' "$prim"
      read -rp "Enter para voltar..." _ || true
    fi
    release_backup
    return 0
  fi

  # ------------------------------------------------------- com backups -----
  if [ "$UI" = yad ]; then
    local cab args=()
    cab="<span size='x-large' foreground='#4169E1'><b>🗄️  Backups do GRUB</b></span>\n"
    cab+="<span foreground='#8b949e'>$(esc "$DISTRO_NAME")  •  $([ "$LIVE" = 1 ] && echo 'live USB' || echo "$(esc "${DISK:-disco local}")")</span>\n\n"
    cab+="<span foreground='#58a6ff'><b>📁 Abaixo segue lista de Backups existentes em:</b></span>\n"
    cab+="<tt>$(esc "$prim")</tt>\n"
    cab+="<span foreground='#3fb950'><b>✅  ${#dirs[@]} backup(s) encontrado(s)</b></span>"

    local h=$((190 + 46 * ${#dirs[@]}))
    [ "$h" -gt 620 ] && h=620
    args=(--form --title="Backups • $DISTRO_NAME" --window-icon="$ICON" \
      --width=620 --height="$h" --center --skip-taskbar --scroll --columns=1 \
      --separator='|' --text="$cab")
    for i in "${!dirs[@]}"; do
      args+=(--field="🗂️:RO" "$(basename "${dirs[$i]}")")
    done
    args+=(--button="Abrir a pasta!folder:5" --button="Fechar!gtk-close:0")
    yad "${args[@]}" >/dev/null 2>&1
    rc=$?
  else
    clear
    printf '%s🗄️  Backups do GRUB%s\n' "$C_TITLE" "$C_0"
    printf '📁 Abaixo segue lista de Backups existentes em:\n  %s\n' "$prim"
    for i in "${!dirs[@]}"; do
      printf '  %s🗂️  %s%s\n' "$C_OK" "$(basename "${dirs[$i]}")" "$C_0"
    done
    printf '\n%s✅  %s backup(s). A pasta fica fora de /root, então o gerenciador abre normalmente.%s\n' \
      "$C_OK" "${#dirs[@]}" "$C_0"
    read -rp "Enter para voltar..." _ || true
  fi

  if [ "$rc" -eq 5 ]; then
    local fm=""
    for fm in dolphin nautilus thunar pcmanfm nemo caja; do
      cmd_exists "$fm" && break
      fm=""
    done
    if [ -n "$fm" ]; then
      open_as_user_dir "$prim" "$fm"
    else
      ui_msg "Backups" "<b>Pasta dos backups:</b>\n<tt>$prim</tt>\n\nCopie o caminho e cole no seu gerenciador de arquivos."
    fi
    # se a pasta aberta está na partição de backup, deixa montada
    if [ -n "${BKP_MP:-}" ]; then
      case "$prim" in "$BKP_MP"/*) return 0 ;; esac
    fi
  fi
  release_backup
  return 0
}

# Abre uma PASTA no gerenciador de arquivos do usuario (sem depender do xdg-open)
# Ambiente REAL da sessão gráfica do usuário (para o Dolphin abrir com o
# tema, fontes e ícones dele — sem isso abre todo branco, estilo padrão).
user_session_env() { # uid → linhas VAR=valor
  local uid="$1" p
  for p in plasmashell kwin_wayland kwin_x11 dolphin; do
    p=$(pgrep -u "$uid" -x "$p" 2>/dev/null | head -1)
    [ -n "$p" ] && break
    p=""
  done
  [ -z "$p" ] && return 1
  tr '\0' '\n' <"/proc/$p/environ" 2>/dev/null |
    grep -aE '^(HOME|USER|LOGNAME|SHELL|PATH|LANG|LANGUAGE|LC_[A-Z]+|DISPLAY|WAYLAND_DISPLAY|XAUTHORITY|XDG_RUNTIME_DIR|XDG_SESSION_TYPE|XDG_SESSION_DESKTOP|XDG_CURRENT_DESKTOP|XDG_DATA_DIRS|XDG_CONFIG_DIRS|XDG_DATA_HOME|XDG_CONFIG_HOME|XDG_CACHE_HOME|DBUS_SESSION_BUS_ADDRESS|KDE_FULL_SESSION|KDE_SESSION_VERSION|KDE_SESSION_UID|KDE_SESSION_PID|QT_QPA_PLATFORM|QT_QPA_PLATFORMTHEME|QT_STYLE_OVERRIDE|QT_SCALE_FACTOR|GDK_SCALE|GTK_THEME|GTK2_RC_FILES|XCURSOR_THEME|XCURSOR_SIZE)='
  return 0
}

open_as_user_dir() {
  local target="$1" fm="${2:-dolphin}" u uid home envs=()
  # rodando como o proprio usuario: abre direto
  if [ "$(id -u)" -ne 0 ]; then
    ("$fm" "$target" >/dev/null 2>&1 &)
    return 0
  fi
  u="${SUDO_USER:-$(getent passwd 1000 2>/dev/null | cut -d: -f1)}"
  [ -z "$u" ] && return 0
  uid=$(id -u "$u" 2>/dev/null || echo 1000)
  home=$(getent passwd "$u" | cut -d: -f6)
  mapfile -t envs < <(user_session_env "$uid")
  if [ "${#envs[@]}" -gt 0 ]; then
    (runuser -u "$u" -- env -i "${envs[@]}" "$fm" "$target" >/dev/null 2>&1 &)
  else
    (runuser -u "$u" -- env HOME="$home" XDG_RUNTIME_DIR="/run/user/$uid" \
      DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
      DISPLAY="${DISPLAY:-:0}" "$fm" "$target" >/dev/null 2>&1 &)
  fi
}

# Abre um arquivo/pasta na sessão do usuário do desktop (mesmo rodando como root)
open_as_user() {
  local target="$1" u uid home
  u="${SUDO_USER:-$(getent passwd 1000 2>/dev/null | cut -d: -f1)}"
  if [ "$(id -u)" -eq 0 ] && [ -n "$u" ] && [ "$u" != "root" ] && cmd_exists runuser; then
    uid=$(id -u "$u" 2>/dev/null || echo 1000)
    home=$(getent passwd "$u" | cut -d: -f6)
    (runuser -u "$u" -- env HOME="$home" XDG_RUNTIME_DIR="/run/user/$uid" \
      DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
      DISPLAY="${DISPLAY:-:0}" xdg-open "$target" >/dev/null 2>&1 &)
  else
    (xdg-open "$target" >/dev/null 2>&1 &)
  fi
}

# ==========================================================================
#                            PAINEL (GUI/TTY)
# ==========================================================================

dashboard_header() {
  printf '<span size="x-large" foreground="#4169E1"><b>KDu9</b></span>  <span size="large"><b>Resgate do GRUB</b></span>\n'
  printf '<span foreground="#8b949e">%s  •  %s</span>\n' "$(esc "$DISTRO_NAME")" "$([ "$LIVE" = 1 ] && echo 'live USB' || echo "$(esc "${DISK:-disco local}")")"
  printf '%s\n' "$(overall_markup)"
}

dashboard_form_args() {
  local i sym
  DASH_ARGS=(--form --title="$APP_NAME" --window-icon="$ICON" --width=860 --height=620 \
    --center --skip-taskbar --separator='|' --scroll --columns=1 \
    --text="$(dashboard_header)")
  for i in "${!ROWS_STATUS[@]}"; do
    case "${ROWS_STATUS[$i]}" in
    ok) sym='<span foreground="#3fb950">✔</span>' ;;
    warn) sym='<span foreground="#d29922">▲</span>' ;;
    bad) sym='<span foreground="#f85149">✖</span>' ;;
    *) sym='<span foreground="#58a6ff">•</span>' ;;
    esac
    DASH_ARGS+=(--field="$sym  $(esc "${ROWS_NAME[$i]}"):RO" "${ROWS_DETAIL[$i]}")
  done
  DASH_ARGS+=(--button="Diagnóstico!gtk-index:10"
    --button="Consertar agora!gtk-execute:20"
    --button="Backup!gtk-save:30"
    --button="Mais opções!gtk-preferences:40"
    --button="Sair!gtk-quit:0")
}

dashboard_yad() {
  local rc
  while :; do
    detect_all >/dev/null 2>&1
    prepare_target ro >/dev/null 2>&1
    collect_status
    release_target
    dashboard_form_args
    yad "${DASH_ARGS[@]}" >/dev/null 2>&1
    rc=$?
    case "$rc" in
    10) flow_diag ;;
    20) flow_repair ;;
    30) flow_backup ;;
    40) menu_extras ;;
    0 | 252) return 0 ;;
    *) return 0 ;;
    esac
  done
}

menu_extras() {
  local specs=(
    "diag|Diagnóstico|Relatório detalhado de cada verificação"
    "restore|Restaurar|Volta um backup e regrava o GRUB"
    "manual|Receita grub>|O que digitar no prompt de emergência"
    "nvram|NVRAM órfã|Remove entradas de boot quebradas do firmware"
    "swap|Swap|Registra a partição swap no /etc/fstab"
    "folder|Backups|Abre a pasta de backups (local e KDu9-Bkp)"
    "doc|Documentação|Guia completo da restauração do GRUB"
  )
  ui_menu "Mais opções" "<b>Ferramentas de manutenção do boot</b>\nEscolha uma opção nos botões abaixo." "${specs[@]}" || return 0
  case "$MENU_ID" in
  diag) flow_diag ;;
  restore) flow_restore ;;
  manual)
    detect_all >/dev/null 2>&1 && prepare_target ro >/dev/null 2>&1
    rescue_instructions
    release_target
    ;;
  nvram)
    detect_all >/dev/null 2>&1 && prepare_target ro >/dev/null 2>&1
    cleanup_nvram
    release_target
    ;;
  swap)
    detect_all >/dev/null 2>&1 && prepare_target rw >/dev/null 2>&1
    activate_swap
    release_target
    ;;
  folder) show_backups_folder ;;
  doc)
    local dpath
    if dpath=$(doc_path); then
      ui_textfile "Documentação • $DISTRO_NAME" "$dpath"
    else
      ui_msg "Documentação" "Guia não encontrado.\nProcurei em:\n<tt>$DOC</tt>\n<tt>$(dirname "${BASH_SOURCE[0]}")</tt>"
    fi
    ;;
  about)
    ui_msg "Sobre" "<b>$APP_NAME</b>  v$APP_VERSION\n\nDiagnóstico e recuperação do GRUB para o sistema KDu9.\n\n<b>Feito a partir do incidente de 19/11/2026</b>\nDocumentação: $DOC\n\nSuporteTecnicoID — www.indexdata.com.br" dialog-information
    ;;
  esac
}

flow_restore() {
  detect_all || return 1
  prepare_target rw || { release_target; ui_error "Restaurar" "Falha ao montar as partições."; return 1; }
  do_restore
  local rc=$?
  release_target
  return "$rc"
}

dashboard_terminal() {
  local choice
  while :; do
    detect_all >/dev/null 2>&1
    prepare_target ro >/dev/null 2>&1
    collect_status
    release_target
    clear
    printf '%s' "$C_TITLE"
    printf '  ██╗  ██╗██████╗   ╗     ╗ █████╗ \n'
    printf '  ██║ ██╔╝██╔══██╗██║   ██║██╔══██╗\n'
    printf '  █████╔╝ ██║  ██║██║   ██║╚█████╗\n'
    printf '  ██╔═██╗ ██║  ██║██║   ██║  ╔══██╗\n'
    printf '  ██║  ██╗██████╔╝╚██████╔╝╚█████╗\n'
    printf '  ╚═╝  ╚═╝╚═════╝  ╚═════╝    ╚══╝ \n'

     printf '%s        KDu9  •  R E S G A T E   D O   G R U B   v%s%s\n' "$C_ACC" "$APP_VERSION" "$C_0"
    printf '  %s%s%s  %s\n' "$C_B" "$DISTRO_NAME" "$C_0" "$([ "$LIVE" = 1 ] && echo '• live USB' || echo "• ${DISK:-local}")"
    render_status_terminal
    if [ "$WORST" = 3 ]; then
      printf '  %s✖  Existem falhas no boot — use a opção 2.%s\n' "$C_BAD" "$C_0"
    elif [ "$WORST" = 2 ]; then
      printf '  %s▲  Tudo funcional, mas há avisos.%s\n' "$C_WARN" "$C_0"
    else
      printf '  %s✔  Boot consistente.%s\n' "$C_OK" "$C_0"
    fi
    printf '  %s1)%s Diagnóstico completo      %s2)%s %sConsertar agora%s\n' \
      "$C_ACC" "$C_0" "$C_ACC" "$C_0" "$C_B" "$C_0"
    printf '  %s3)%s Backup                   %s4)%s Mais opções\n' "$C_ACC" "$C_0" "$C_ACC" "$C_0"
    printf '  %s0)%s Sair\n' "$C_ACC" "$C_0"
    read -rp "  Escolha: " choice
    case "$choice" in
    1) flow_diag ;;
    2) flow_repair ;;
    3) flow_backup ;;
    4) menu_extras ;;
    0 | q | Q) return 0 ;;
    esac
    printf '\n'
    read -rp "  Enter para voltar ao painel..." _ || true
  done
}

dashboard_whiptail() {
  local choice
  while :; do
    detect_all >/dev/null 2>&1
    prepare_target ro >/dev/null 2>&1
    collect_status
    release_target
    local resumo=""
    if [ "$WORST" = 3 ]; then resumo="[FALHAS] use Consertar agora"
    elif [ "$WORST" = 2 ]; then resumo="[avisos] sistema deve iniciar"
    else resumo="[OK] boot consistente"; fi
    choice=$(whiptail --title "$APP_NAME  v$APP_VERSION" \
      --menu "$DISTRO_NAME  •  $resumo\n$([ "$LIVE" = 1 ] && echo 'live USB' || echo "${DISK:-disco local}")" \
      22 84 10 \
      "1" "Diagnóstico completo" \
      "2" "Consertar agora (backup + grub-install)" \
      "3" "Backup do GRUB" \
      "4" "Mais opções" \
      "0" "Sair" 3>&1 1>&2 2>&3) || return 0
    case "$choice" in
    1) flow_diag ;;
    2) flow_repair ;;
    3) flow_backup ;;
    4) menu_extras ;;
    0) return 0 ;;
    esac
  done
}

run_panel() {
  detect_all >/dev/null 2>&1 || true
  case "$UI" in
  yad) dashboard_yad ;;
  whiptail) dashboard_whiptail ;;
  *) dashboard_terminal ;;
  esac
}

# ==========================================================================
#                                CLI
# ==========================================================================

usage() {
  printf '%s' "$C_TITLE"
  cat <<'EOF'
  ██╗  ██╗██████╗   ╗     ╗ █████╗
  ██║ ██╔╝██╔══██╗██║   ██║██╔══██╗
  █████╔╝ ██║  ██║██║   ██║╚█████╗
  ██╔═██╗ ██║  ██║██║   ██║  ╔══██╗
  ██║  ██╗██████╔╝╚██████╔╝╚█████╗
  ╚═╝  ╚═╝╚═════╝  ╚═════╝    ╚══╝
  KDu9
  
  
  
  
  
EOF
  printf '%s' "$C_0"
  cat <<EOF

  KDu9 • Resgate do GRUB  v$APP_VERSION

  Uso:
    $(basename "$0")                 painel gráfico (ou menu de texto)
    $(basename "$0") --diag          diagnóstico; retorna 0=ok 2=aviso 3=falha
    $(basename "$0") --repair        repara o GRUB (pede confirmação)
    $(basename "$0") --backup        faz backup dos arquivos de boot
    $(basename "$0") --manual        receita para o prompt grub>
    $(basename "$0") --cleanup       remove entradas órfãs da NVRAM
    $(basename "$0") --selftest      confere se tudo que o reparo precisa existe

  Opções:
    --yes            não pergunta nada (use com cuidado)
    --dry-run        mostra os comandos sem executar
    --root DEV       força a partição raiz   (ex.: /dev/sda3)
    --esp DEV        força a partição EFI    (ex.: /dev/sda2)
    --id NOME        bootloader-id           (padrão: $DEFAULT_BOOTLOADER_ID)
    --tty | --gui    força o tipo de interface
    --log ARQUIVO    grava o log no caminho indicado
    --version        mostra a versão

  Códigos de saída: 0 = ok, 2 = avisos, 3 = falhas, 1 = erro de execução.

  Documentação: $DOC
EOF
}

main() {
  local ORIG_ARGS=("$@")
  MODE=""
  while [ $# -gt 0 ]; do
    case "$1" in
    --diag | --check) MODE="diag" ;;
    --repair) MODE="repair" ;;
    --backup) MODE="backup" ;;
    --restore) MODE="restore" ;;
    --manual) MODE="manual" ;;
    --cleanup) MODE="cleanup" ;;
    --selftest | --test) MODE="selftest" ;;
    --yes | -y) ASSUME_YES=1 ;;
    --dry-run | -n) DRY=1 ;;
    --root) shift; KDU9_ROOTDEV="$1" ;;
    --esp) shift; KDU9_ESPDEV="$1" ;;
    --id) shift; BOOTLOADER_ID="$1" ;;
    --tty) KDU9_UI="tty" ;;
    --gui) KDU9_UI="yad" ;;
    --log) shift; KDU9_LOG="$1" ;;
    -h | --help) usage; exit 0 ;;
    --version | -V) echo "$APP_NAME v$APP_VERSION"; exit 0 ;;
    *) ;; # argumento desconhecido: ignorado
    esac
    shift
  done

  [ -n "$MODE" ] && BATCH=1
  if [ "$BATCH" = 1 ] && [ -z "${KDU9_UI:-}" ]; then
    KDU9_UI="tty"
  fi

  # ---- root (o autoteste roda como usuário comum)
  if [ "$(id -u)" -ne 0 ] && [ "$MODE" != "selftest" ]; then
    [ "${KDU9_SEM_BIP:-0}" = 1 ] || bip3   # 3 bips antes de pedir a senha
    local SELF XAUTH
    SELF=$(readlink -f "$0")
    XAUTH="${XAUTHORITY:-}"
    if [ -z "$XAUTH" ]; then
      XAUTH=$(ls /run/user/"$(id -u)"/xauth_* 2>/dev/null | head -1)
    fi
    if [ "${KDU9_NO_ESCALATE:-0}" = 1 ]; then
      echo "Este script precisa de root." >&2
      exit 1
    fi
    if [ "$BATCH" = 0 ] && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && cmd_exists pkexec; then
      exec pkexec env DISPLAY="${DISPLAY:-}" WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
        XAUTHORITY="$XAUTH" XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}" \
        LANG="${LANG:-}" LC_ALL="${LC_ALL:-}" \
        KDU9_UI="${KDU9_UI:-}" "$SELF" "${ORIG_ARGS[@]}"
    elif [ -t 0 ] && cmd_exists sudo; then
      exec sudo -E "$SELF" "${ORIG_ARGS[@]}"
    else
      echo "Execute como root: sudo $SELF ${ORIG_ARGS[*]}" >&2
      exit 1
    fi
  fi

  TMPD=$(mktemp -d "${TMPDIR:-/tmp}/kdu9-grub.XXXXXX")
  trap 'rm -rf "$TMPD"' EXIT

  ui_init

  # ---- log
  local ts; ts=$(now_ts)
  if [ -n "${KDU9_LOG:-}" ]; then
    LOG="$KDU9_LOG"
    mkdir -p "$(dirname "$LOG")" 2>/dev/null
  else
    LOG="/var/log/kdu9-grub-rescue-$ts.log"
    { : >"$LOG"; } 2>/dev/null || LOG="$TMPD/kdu9-grub-rescue-$ts.log"
  fi
  { : >"$LOG"; } 2>/dev/null || true
  log "KDu9-Grub-Rescue v$APP_VERSION — $(date '+%d/%m/%Y %H:%M:%S')"
  log "Interface: $UI • modo: ${MODE:-painel} • dry-run=$DRY • yes=$ASSUME_YES"

  local rc=0
  case "$MODE" in
  diag)
    flow_diag
    rc=$?
    if [ "$rc" -eq 0 ]; then
      case "$WORST" in
      3) rc=3 ;;
      2) rc=2 ;;
      *) rc=0 ;;
      esac
    fi
    ;;
  backup)
    flow_backup
    rc=$?
    ;;
  repair)
    flow_repair
    rc=$?
    ;;
  restore)
    flow_restore
    rc=$?
    ;;
  manual)
    if detect_all && prepare_target ro; then
      rescue_instructions
    fi
    release_target
    ;;
  cleanup)
    if detect_all && prepare_target ro; then
      cleanup_nvram
    fi
    release_target
    ;;
  selftest)
    detect_live >/dev/null 2>&1 || true
    flow_selftest
    rc=$?
    ;;
  *)
    run_panel
    rc=0
    ;;
  esac

  log "Fim. rc=$rc worst=$WORST"
  [ -n "$LOG" ] && printf '\nLog completo: %s\n' "$LOG" >&2
  exit "$rc"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
