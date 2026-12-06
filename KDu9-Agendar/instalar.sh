#!/usr/bin/env bash
# Instala o KDu9 Agendar (cópia simples). Não precisa de sudo se /opt for gravável.
set -u
ORIGEM="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="/opt/Scripts/Progs/KDu9-Sw-Center/Agenda"
mkdir -p "$DEST" "$HOME/.local/bin" "$HOME/.local/share/applications" || exit 1
cp -f "$ORIGEM/kdu9-agendar.sh" "$ORIGEM/kdu9-agenda-lembrete.sh" "$DEST/"
chmod +x "$DEST/kdu9-agendar.sh" "$DEST/kdu9-agenda-lembrete.sh"
cp -f "$ORIGEM/KDu9-Agendar.png" "$ORIGEM/KDu9-Agendar-Editar.png" "$DEST/"
chmod +x "$DEST/KDu9-Agendar.png" "$DEST/KDu9-Agendar-Editar.png"
# wrapper de compatibilidade
cat > "$HOME/.local/bin/kdu9-agendar.sh" << 'W'
#!/usr/bin/env bash
exec /opt/Scripts/Progs/KDu9-Sw-Center/Agenda/kdu9-agendar.sh "$@"
W
chmod +x "$HOME/.local/bin/kdu9-agendar.sh"
# atalho (ajuste o caminho do ícone se quiser)
cp -f "$ORIGEM/kdu9-agendar.desktop" "$HOME/.local/share/applications/" 2>/dev/null || true
echo "OK. Abra pelo menu (KDu9 Agendar) ou rode: $DEST/kdu9-agendar.sh"
