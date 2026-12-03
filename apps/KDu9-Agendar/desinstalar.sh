#!/usr/bin/env bash
# KDu9 Agendar — desinstalador
set -u
TUDO=0
[ "${1:-}" = "--tudo" ] && TUDO=1
DEST="${KDU9_PREFIX:-$HOME/.local/share/kdu9}/KDu9-Agendar"
MENU="$HOME/.local/share/applications"
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
[ -n "$DESK" ] || DESK="$HOME/Desktop"

printf '\nKDu9 Agendar — desinstalação\n\n'
if [ "$TUDO" -eq 1 ]; then
    read -rp "Remover o programa E os compromissos/backups? (s/N) " r
    case "$r" in s|S|sim|SIM) ;; *) echo "Cancelado."; exit 0 ;; esac
else
    read -rp "Remover o programa (mantendo os compromissos)? (s/N) " r
    case "$r" in s|S|sim|SIM) ;; *) echo "Cancelado."; exit 0 ;; esac
fi

rm -f "$MENU/kdu9-agendar.desktop" "$MENU/kdu9-agendar-desinstalar.desktop" \
      "$DESK/kdu9-agendar.desktop" "$DESK/Desinstalar-KDu9-Agendar.desktop" \
      "$HOME/.local/bin/kdu9-agendar"
if [ "$TUDO" -eq 1 ]; then
    rm -rf "$DEST" && echo "Programa e dados removidos."
else
    rm -f "$DEST/kdu9-agendar.sh" "$DEST/kdu9-relatorio.sh"
    echo "Programa removido. Compromissos mantidos em: $DEST/Agendamentos"
fi
update-desktop-database "$MENU" >/dev/null 2>&1 || true
kbuildsycoca6 >/dev/null 2>&1 || kbuildsycoca5 >/dev/null 2>&1 || true
