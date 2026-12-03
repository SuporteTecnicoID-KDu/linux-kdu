#!/bin/bash
# ==========================================================================
# Projeto          : Linux KDu9-Ion-Final (Index Data)
# Script           : KDu9-Patch-GRUB-UUID  (patch de um clique)
# Criado em        : 20/11/2026 — correção do bug de UUID do instalador manual
# Identidade       : Royal Blue (#4169E1)
# --------------------------------------------------------------------------
# Conserta em UM clique o boot de máquinas instaladas em modo manual:
# fstab, menu do GRUB e atalhos da ESP com UUID de outra máquina.
#
# Uso:
#   duplo clique (abre no Konsole e pede a senha, com 3 bips antes)
#   ./KDu9-Patch-GRUB-UUID.sh              repara
#   ./KDu9-Patch-GRUB-UUID.sh --diag       só diagnostica
#   ./KDu9-Patch-GRUB-UUID.sh --backup     só faz backup
#
# Quem faz o trabalho é o KDu9-Grub-Rescue.sh (mesma pasta, ou em
# /opt/Scripts/KDu9-Grub-Rescue).
# ==========================================================================
set -u

APP="KDu9 • Patch do GRUB (UUID)"
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASKPASS="$AQUI/KDu9-Sudo-Askpass.sh"

C_0=$'\033[0m'
C_T=$'\033[1;38;5;69m'
C_G=$'\033[1;32m'
C_Y=$'\033[1;33m'
C_R=$'\033[1;31m'
C_B=$'\033[38;5;245m'

# ---- acha o Resgate do GRUB -----------------------------------------------
RESCUE="${KDU9_RESCUE:-}"
if [ -z "$RESCUE" ]; then
  for c in "$AQUI/KDu9-Grub-Rescue.sh" \
    /opt/Scripts/KDu9-Grub-Rescue \
    /opt/Scripts/Progs/KDu9-Sw-Center/KDu9-GRUB-Rescue/KDu9-Grub-Rescue.sh; do
    [ -f "$c" ] && { RESCUE="$c"; break; }
  done
fi
if [ -z "$RESCUE" ]; then
  printf '%s❌ Não encontrei o KDu9-Grub-Rescue.sh%s\n' "$C_R" "$C_0"
  printf '   Coloque este patch na mesma pasta do Resgate do GRUB.\n'
  read -rp "Enter para fechar..." _
  exit 1
fi

cabecalho() {
  clear 2>/dev/null
  printf '%s' "$C_T"
  printf '  ██╗  ██╗██████╗   ╗     ╗ █████╗ \n'
  printf '  ██║ ██╔╝██╔══██╗██║   ██║██╔══██╗\n'
  printf '  █████╔╝ ██║  ██║██║   ██║╚█████╗\n'
  printf '  ██╔═██╗ ██║  ██║██║   ██║  ╔══██╗\n'
  printf '  ██║  ██╗██████╔╝╚██████╔╝╚█████╗\n'
  printf '  ╚═╝  ╚═╝╚═════╝  ╚═════╝    ╚══╝ \n'
  
  
  
  
  
  printf '%s        KDu9  •  CORREÇÃO  DO  BOOT  •  UUID  DO  GRUB%s\n\n' "$C_T" "$C_0"
}

# ---- pede a senha com 3 bips (o dono às vezes está longe da tela) ---------
escalar() {
  local i=0
  while [ "$i" -lt 3 ]; do
    i=$((i + 1))
    { command -v paplay >/dev/null 2>&1 &&
      paplay /usr/share/sounds/freedesktop/stereo/bell.oga; } 2>/dev/null || printf '\a'
    sleep 0.2
  done
  if [ -x "$ASKPASS" ]; then
    export SUDO_ASKPASS="$ASKPASS"
    exec sudo -A -E "$0" "$@"
  fi
  exec sudo -E "$0" "$@"
}

# ---- sem terminal (duplo clique): reabre no Konsole -----------------------
if [ ! -t 1 ] && [ "${KDU9_NO_TERMINAL:-0}" != 1 ]; then
  for t in konsole xfce4-terminal gnome-terminal xterm; do
    command -v "$t" >/dev/null 2>&1 || continue
    case "$t" in
    konsole) exec konsole -e bash -c "'$0' $*; echo; read -rp 'Enter para fechar...' _" ;;
    xfce4-terminal) exec xfce4-terminal -x bash -c "'$0' $*; read -rp 'Enter para fechar...' _" ;;
    gnome-terminal) exec gnome-terminal -- bash -c "'$0' $*; read -rp 'Enter para fechar...' _" ;;
    xterm) exec xterm -e bash -c "'$0' $*; read -rp 'Enter para fechar...' _" ;;
    esac
  done
fi

# ---- modo (antes de pedir senha: --help não precisa de root) -------------
MODO="repair"
case "${1:-}" in
--diag | --check) MODO="diag" ;;
--backup) MODO="backup" ;;
--help | -h)
  printf 'Uso: %s [--diag|--backup|--help]\n' "$(basename "$0")"
  exit 0
  ;;
esac

# ---- root ---------------------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
  cabecalho
  printf '  %sℹ️  Para corrigir o boot é preciso senha de administrador.%s\n' "$C_B" "$C_0"
  printf '  %s🔔 Três bipes tocando agora — a janela da senha vai abrir.%s\n\n' "$C_B" "$C_0"
  escalar "$@"
fi

cabecalho
printf '  %sScript:%s %s\n' "$C_B" "$C_0" "$RESCUE"
printf '  %sData  :%s %s\n\n' "$C_B" "$C_0" "$(date '+%d/%m/%Y %H:%M:%S')"

case "$MODO" in
diag)
  "$RESCUE" --diag --tty
  RC=$?
  ;;
backup)
  "$RESCUE" --backup --yes --tty
  RC=$?
  ;;
*)
  printf '  %s🔧 Reparando fstab, menu do GRUB e atalhos da ESP...%s\n\n' "$C_Y" "$C_0"
  "$RESCUE" --repair --yes --tty
  RC=$?
  ;;
esac

printf '\n'
case "$RC" in
0)
  printf '%s✅ Tudo certo: o boot está consistente.%s\n' "$C_G" "$C_0"
  printf '   Reinicie a máquina para conferir.\n'
  ;;
2)
  printf '%s✅ Boot corrigido, com avisos.%s Veja o relatório acima.\n' "$C_G" "$C_0"
  ;;
3)
  printf '%s⚠️  Ainda há falhas.%s Rode o Resgate do GRUB no modo gráfico para ver o diagnóstico.\n' "$C_Y" "$C_0"
  ;;
*)
  printf '%s❌ O reparo não terminou.%s Guarde esta tela e peça suporte.\n' "$C_R" "$C_0"
  ;;
esac

if [ -t 0 ]; then
  printf '\n'
  read -rp "Enter para fechar..." _
fi
exit "$RC"
