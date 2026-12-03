#!/usr/bin/env bash
# ===========================================================================
# kdu9-relatorio.sh — PADRÃO ÚNICO de montagem de telas de relatório do KDu9
# ---------------------------------------------------------------------------
# Origem do desenho: tela de relatórios do KDu9 • Resgate do GRUB
#   KDu9-GRUB-Rescue/KDu9-Grub-Rescue.sh  (report_text + ui_textfile)
#
# Qualquer script do KDu9 deve usar ESTE módulo para mostrar relatórios,
# listagens, diagnósticos e resumos. Nada de montar `yad --list` com colunas
# misturadas: o padrão é um TEXTO alinhado, aberto com `yad --text-info`.
#
# COMO USAR (copie este trecho):
#
#   . /opt/Scripts/Progs/KDu9-Sw-Center/kdu9-relatorio.sh
#   TMP="$(kdu_rel_temp)"; trap 'rm -rf "$TMP"' EXIT
#   OUT="$TMP/relatorio.txt"
#
#   kdu_rel_cabecalho "$OUT" "KDu9 • Meu Relatório" "$(date '+%d/%m/%Y %H:%M')"
#   kdu_rel_secao "$OUT" "CONCLUÍDOS" 3 "QUANDO" "DESCRIÇÃO"
#   kdu_rel_linha "$OUT" "☑" "2026-12-01" "Tarefa terminada"
#   kdu_rel_vazio  "$OUT" "(nada por aqui)"
#   kdu_rel_secao "$OUT" "AGENDADOS" 2 "QUANDO" "DESCRIÇÃO"
#   kdu_rel_linha "$OUT" "☐" "2026-12-25" "Natal"
#   kdu_rel_rodape "$OUT" "3 concluído(s) e 2 agendado(s)." "Arquivo: ~/.meus-dados.txt"
#
#   kdu_rel_mostrar "$OUT" "KDu9 • Meu Relatório" \
#       --button="Novo:2" --button="Fechar!gtk-close:1"
#   case $? in 2) novo;; *) exit 0;; esac
#
# REGRAS DO PADRÃO
#   • tema escuro Royal Blue (#1a1a2e / #4169E1), o mesmo do GRUB Rescue;
#   • cabeçalho e rodapé com ════, separadores de seção com ────;
#   • uma coluna de símbolo (☑ ☐ ✅ ⚠️ ❌ ℹ️), duas colunas de texto alinhadas
#     com printf (larguras configuráveis em KDU9_REL_W1 / KDU9_REL_W2);
#   • ações ficam em BOTÕES do --text-info; se precisar escolher um item,
#     abra uma janela de lista SIMPLES separada — nunca misture seções na lista;
#   • sem cores ANSI: o texto é Monospace 10 e legível também no live USB.
# ===========================================================================

KDU9_REL_LINHA='════════════════════════════════════════════════════════════════'
KDU9_REL_TRACO='──────────────────────────────────────────────────────────────'
KDU9_REL_W1="${KDU9_REL_W1:-3}"     # coluna do símbolo
KDU9_REL_W2="${KDU9_REL_W2:-17}"    # coluna de data/chave

# Tema: idem ao relatório do Resgate do GRUB (evita `-z` em variáveis herdadas)
kdu_rel_tema() {
    export GTK_THEME="${KDU9_REL_TEMA:-KDu9Royal}"
    _REL_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
    export XDG_DATA_DIRS="$_REL_DIR:${_REL_DIR}/themes:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
}
kdu_rel_tema

kdu_rel_temp() { mktemp -d "${TMPDIR:-/tmp}/kdu9-relatorio.XXXXXX"; }

kdu_rel_cabecalho() { # arquivo  titulo  [subtitulo]
    local out="$1" titulo="$2" sub="${3:-}"
    {
        printf '%s\n' "$KDU9_REL_LINHA"
        printf '  %s\n' "$titulo"
        [ -n "$sub" ] && printf '  %s\n' "$sub"
        printf '%s\n' "$KDU9_REL_LINHA"
    } > "$out"
}

kdu_rel_secao() { # arquivo  titulo  [total] [titulo_col2] [titulo_col3]
    local out="$1" titulo="$2" total="${3:-}" c2="${4:-}" c3="${5:-DESCRIÇÃO}"
    {
        printf '\n'
        printf '  ▓▓  %s' "$titulo"
        [ -n "$total" ] && printf '  (%s)' "$total"
        printf '\n'
        printf '  %s\n' "$KDU9_REL_TRACO"
        printf '  %-*s %-*s %s\n' "$KDU9_REL_W1" "" "$KDU9_REL_W2" "$c2" "$c3"
        printf '  %s\n' "$KDU9_REL_TRACO"
    } >> "$out"
}

kdu_rel_linha() { # arquivo  simbolo  coluna2  coluna3
    printf '  %-*s %-*s %s\n' "$KDU9_REL_W1" "${2:-}" "$KDU9_REL_W2" "${3:-}" "${4:-}" >> "$1"
}

kdu_rel_vazio() { # arquivo  [texto]
    printf '  %-*s %s\n' "$KDU9_REL_W1" "—" "${2:-(nenhum item)}" >> "$1"
}

kdu_rel_rodape() { # arquivo  resultado  [linha extra ...]
    local out="$1" resultado="${2:-}" l; shift $(( $# > 1 ? 2 : $# ))
    {
        printf '\n  RESULTADO: %s\n' "$resultado"
        for l in "$@"; do printf '  %s\n' "$l"; done
    } >> "$out"
}

kdu_rel_mostrar() { # arquivo  titulo  [opções/botões do yad ...]
    local arquivo="$1" titulo="$2"; shift 2
    local -a args=(--text-info --title="$titulo" \
        --window-icon="${KDU9_REL_ICON:-appointment-new}" \
        --filename="$arquivo" \
        --width="${KDU9_REL_LARGURA_PX:-900}" --height="${KDU9_REL_ALTURA_PX:-620}" \
        --fontname="${KDU9_REL_FONTE:-Monospace 10}" --wrap --center --skip-taskbar)
    if [ "$#" -eq 0 ]; then
        args+=(--button="Fechar!gtk-close:1")
    else
        args+=("$@")
    fi
    yad "${args[@]}" >/dev/null 2>&1
}

# Chamado direto (bash kdu9-relatorio.sh) = demonstração do padrão
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    D="$(kdu_rel_temp)" || exit 1
    trap 'rm -rf "$D"' EXIT
    F="$D/exemplo.txt"
    kdu_rel_cabecalho "$F" "KDu9 • Exemplo de relatório" "$(date '+%d/%m/%Y %H:%M:%S')"
    kdu_rel_secao "$F" "TICADOS" 1 "QUANDO" "COMPROMISSO"
    kdu_rel_linha "$F" "☑" "2026-12-01" "Exemplo já concluído"
    kdu_rel_secao "$F" "AGENDADOS" 1 "QUANDO" "COMPROMISSO"
    kdu_rel_linha "$F" "☐" "2026-12-25" "Exemplo futuro"
    kdu_rel_rodape "$F" "1 ticado e 1 agendado." "Este é o padrão único de relatório do KDu9."
    kdu_rel_mostrar "$F" "KDu9 • Exemplo de relatório" --button="Fechar!gtk-close:1"
fi
