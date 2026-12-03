#!/usr/bin/env bash
# KDu9 Resgate do GRUB — instalador (sem root, por usuário)
set -u
APP_NOME="KDu9 — Resgate do GRUB"
DIR_NOME="KDu9-Recuperacao-Grub"
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$AQUI/src"
PREFIX="${KDU9_PREFIX:-$HOME/.local/share/kdu9}"
DEST="$PREFIX/$DIR_NOME"
MENU="$HOME/.local/share/applications"
BIN="$HOME/.local/bin"
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
[ -n "$DESK" ] || DESK="$HOME/Desktop"

ok()   { printf ' \033[32m[ok]\033[0m %s\n' "$*"; }
aviso(){ printf ' \033[33m[aviso]\033[0m %s\n' "$*"; }
erro() { printf '\033[31mERRO:\033[0m %s\n' "$*" >&2; }

printf '\n===================================================\n'
printf ' %s — instalação\n' "$APP_NOME"
printf '===================================================\n\n'

if [ "$(id -u)" -eq 0 ] && [ -z "${KDU9_PERMITIR_ROOT:-}" ]; then
    erro "Não rode como root. Execute como o usuário que vai usar o resgate."
    exit 1
fi
for c in yad efibootmgr; do
    command -v "$c" >/dev/null 2>&1 || aviso "$c não encontrado — instale com: sudo apt install $c"
done

mkdir -p "$DEST" "$MENU" "$BIN" || { erro "Não consegui criar $DEST"; exit 1; }
cp -a "$SRC/." "$DEST/"
chmod +x "$DEST/KDu9-Grub-Rescue.sh" "$DEST/KDu9-Patch-GRUB-UUID.sh" \
         "$DEST/KDu9-Grub-Audit" "$DEST/KDu9-Sudo-Askpass.sh" "$DEST/testes/"*.sh 2>/dev/null || true
mkdir -p "$DEST/backups" && chmod 777 "$DEST/backups" 2>/dev/null || true

sed "s|@APP@|$DEST|g" "$SRC/kdu9-grub-rescue.desktop.in" > "$MENU/kdu9-resgate-grub.desktop"
sed "s|@APP@|$DEST|g" "$SRC/kdu9-corrigir-grub.desktop.in" > "$MENU/kdu9-corrigir-grub.desktop"
chmod 644 "$MENU/kdu9-resgate-grub.desktop" "$MENU/kdu9-corrigir-grub.desktop"
if [ -d "$DESK" ]; then
    cp -f "$MENU/kdu9-resgate-grub.desktop" "$DESK/KDu9-Resgate-do-GRUB.desktop"
    cp -f "$MENU/kdu9-corrigir-grub.desktop" "$DESK/KDu9-Corrigir-o-GRUB.desktop"
    chmod +x "$DESK/KDu9-Resgate-do-GRUB.desktop" "$DESK/KDu9-Corrigir-o-GRUB.desktop" 2>/dev/null || true
    ok "Ícones criados no desktop: $DESK"
fi
ln -sfn "$DEST/KDu9-Grub-Rescue.sh" "$BIN/kdu9-grub-rescue"
ln -sfn "$DEST/KDu9-Patch-GRUB-UUID.sh" "$BIN/kdu9-corrigir-grub"

cat > "$MENU/kdu9-resgate-grub-desinstalar.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Desinstalar KDu9 Resgate do GRUB
Comment=Remove o programa (os backups são mantidos por padrão)
Exec=bash $DEST/desinstalar.sh
Terminal=true
Icon=edit-delete
Categories=System;
DESKTOP
if [ -d "$DESK" ]; then
    cp -f "$MENU/kdu9-resgate-grub-desinstalar.desktop" "$DESK/Desinstalar-KDu9-Resgate-GRUB.desktop"
    chmod +x "$DESK/Desinstalar-KDu9-Resgate-GRUB.desktop" 2>/dev/null || true
fi

update-desktop-database "$MENU" >/dev/null 2>&1 || true
kbuildsycoca6 >/dev/null 2>&1 || kbuildsycoca5 >/dev/null 2>&1 || true

printf '\n'
ok "Instalado em: $DEST"
ok "Abra por KDu9 — Resgate do GRUB (desktop/menu) ou: kdu9-grub-rescue"
printf '\n'
