#!/usr/bin/env bash
# KDu9 Resgate do GRUB — desinstalador
set -u
TUDO=0
[ "${1:-}" = "--tudo" ] && TUDO=1
DEST="${KDU9_PREFIX:-$HOME/.local/share/kdu9}/KDu9-Recuperacao-Grub"
MENU="$HOME/.local/share/applications"
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
[ -n "$DESK" ] || DESK="$HOME/Desktop"

printf '\nKDu9 Resgate do GRUB — desinstalação\n\n'
if [ "$TUDO" -eq 1 ]; then
    read -rp "Remover o programa E todos os backups do GRUB? (s/N) " r
else
    read -rp "Remover o programa (mantendo os backups)? (s/N) " r
fi
case "$r" in s|S|sim|SIM) ;; *) echo "Cancelado."; exit 0 ;; esac

rm -f "$MENU/kdu9-resgate-grub.desktop" "$MENU/kdu9-corrigir-grub.desktop" \
      "$MENU/kdu9-resgate-grub-desinstalar.desktop" \
      "$DESK/KDu9-Resgate-do-GRUB.desktop" "$DESK/KDu9-Corrigir-o-GRUB.desktop" \
      "$DESK/Desinstalar-KDu9-Resgate-GRUB.desktop" \
      "$HOME/.local/bin/kdu9-grub-rescue" "$HOME/.local/bin/kdu9-corrigir-grub"
if [ "$TUDO" -eq 1 ]; then
    rm -rf "$DEST" && echo "Programa e backups removidos."
else
    find "$DEST" -mindepth 1 -maxdepth 1 ! -name backups -exec rm -rf {} + 2>/dev/null || true
    echo "Programa removido. Backups mantidos em: $DEST/backups"
fi
update-desktop-database "$MENU" >/dev/null 2>&1 || true
kbuildsycoca6 >/dev/null 2>&1 || kbuildsycoca5 >/dev/null 2>&1 || true
