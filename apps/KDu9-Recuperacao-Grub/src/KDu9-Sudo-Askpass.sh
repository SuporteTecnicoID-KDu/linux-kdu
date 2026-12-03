#!/bin/sh
# ==========================================================================
# Projeto          : Linux KDu9-Ion-Final (Index Data)
# Script           : KDu9-Sudo-Askpass
# Criado em        : 20/11/2026 (pedido do dono: 3 bips antes da senha)
# Identidade       : Royal Blue (#4169E1)
# --------------------------------------------------------------------------
# Usado como SUDO_ASKPASS: toca 3 bips e SÓ DEPOIS abre a janela do kdialog
# pedindo a senha. Assim, quem está longe da tela ouve o pedido.
#
# Uso:
#   export SUDO_ASKPASS=/opt/Scripts/KDu9-Sudo-Askpass.sh
#   sudo -A comando
#
# Já vem configurado em ~/.config/environment.d/60-kdu9-askpass.conf
# e no ~/.bashrc do usuário.
# ==========================================================================
set -u

SOM="/usr/share/sounds/freedesktop/stereo/bell.oga"
ALERTA="${1:-Senha de administrador — digite para continuar}"

tocar() {
  [ -r "$SOM" ] || return 1
  if command -v paplay >/dev/null 2>&1; then
    paplay "$SOM" >/dev/null 2>&1 && return 0
  fi
  if command -v pw-play >/dev/null 2>&1; then
    pw-play "$SOM" >/dev/null 2>&1 && return 0
  fi
  if command -v aplay >/dev/null 2>&1; then
    aplay -q "$SOM" >/dev/null 2>&1 && return 0
  fi
  return 1
}

i=0
while [ "$i" -lt 3 ]; do
  i=$((i + 1))
  tocar || printf '\a'
  sleep 0.25
done

[ "${KDU9_BIP_ONLY:-0}" = 1 ] && exit 0

# último recurso: sem ambiente gráfico, lê a senha do terminal
if [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && [ -t 0 ]; then
  printf '%s: ' "$ALERTA" >&2
  read -r senha
  printf '%s\n' "$senha"
  exit 0
fi

exec kdialog --password "$ALERTA"
