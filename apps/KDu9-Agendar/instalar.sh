#!/usr/bin/env bash
# KDu9 Agendar — instalador (sem root, por usuário)
set -u
APP_NOME="KDu9 Agendar"
DIR_NOME="KDu9-Agendar"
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
    erro "Não rode como root. Execute como o usuário que vai usar a agenda."
    erro "Para instalar no sistema, rode com KDU9_PREFIX=/opt/kdu9 e ajuste as permissões."
    exit 1
fi
command -v yad >/dev/null 2>&1 || aviso "yad não encontrado — instale com: sudo apt install yad"

mkdir -p "$DEST/Agendamentos" "$MENU" "$BIN" || { erro "Não consegui criar $DEST"; exit 1; }
cp -f "$SRC/kdu9-agendar.sh" "$SRC/kdu9-relatorio.sh" "$DEST/"
cp -a "$SRC/themes" "$SRC/icones" "$DEST/"
chmod +x "$DEST/kdu9-agendar.sh"

# Migra os compromissos da instalação central do KDu9, sem sobrescrever nada.
ANTIGO="/opt/Scripts/Progs/KDu9-Sw-Center/Agenda/Agendamentos"
if [ -d "$ANTIGO" ]; then
    for f in kdu9-agenda.txt kdu9-agenda-concluidos.txt kdu9-agenda-reabertos.txt; do
        if [ -s "$DEST/Agendamentos/$f" ] || [ ! -f "$ANTIGO/$f" ]; then continue; fi
        cp -f "$ANTIGO/$f" "$DEST/Agendamentos/$f" && ok "Compromissos migrados: $f"
    done
fi

sed "s|@APP@|$DEST|g" "$SRC/kdu9-agendar.desktop.in" > "$MENU/kdu9-agendar.desktop"
chmod 644 "$MENU/kdu9-agendar.desktop"
if [ -d "$DESK" ]; then
    cp -f "$MENU/kdu9-agendar.desktop" "$DESK/kdu9-agendar.desktop"
    chmod +x "$DESK/kdu9-agendar.desktop" 2>/dev/null || true
    ok "Ícone criado no desktop: $DESK"
fi
ln -sfn "$DEST/kdu9-agendar.sh" "$BIN/kdu9-agendar"

# Lançador de desinstalação (1 clique)
cat > "$MENU/kdu9-agendar-desinstalar.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Desinstalar KDu9 Agendar
Comment=Remove o programa e mantém os compromissos
Exec=bash $DEST/desinstalar.sh
Terminal=true
Icon=edit-delete
Categories=Utility;
DESKTOP
if [ -d "$DESK" ]; then
    cp -f "$MENU/kdu9-agendar-desinstalar.desktop" "$DESK/Desinstalar-KDu9-Agendar.desktop"
    chmod +x "$DESK/Desinstalar-KDu9-Agendar.desktop" 2>/dev/null || true
fi

update-desktop-database "$MENU" >/dev/null 2>&1 || true
kbuildsycoca6 >/dev/null 2>&1 || kbuildsycoca5 >/dev/null 2>&1 || true

printf '\n'
ok "Instalado em: $DEST"
ok "Abra pelo ícone KDu9 Agendar (desktop/menu) ou pelo comando: kdu9-agendar"
printf '\n'
