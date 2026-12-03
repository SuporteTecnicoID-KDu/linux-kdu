#!/usr/bin/env bash
# ===========================================================================
# KDu9 Agendar — agenda falada do Linux KDu9 (versão centralizada)
# ---------------------------------------------------------------------------
# Antes vivia em ~/.local/bin/kdu9-agendar.sh. Agora mora aqui, na pasta
# central de scripts do KDu, junto com o resto do sistema:
#     /opt/Scripts/Progs/KDu9-Sw-Center/Agenda/kdu9-agendar.sh
#
# CHAMADAS:
#   - Desktop : ~/Desktop/kdu9-agendar.desktop
#   - Voz     : comando "agendar" em ~/.config/kdu9/treino-fala.conf
#   - Terminal: kdu9-agendar.sh
#
# TELAS:
#   1) Apresentação do sistema (com botão de ouvir em voz alta);
#   2) Relatório PADRÃO KDu9 (kdu9-relatorio.sh), com TICADOS e AGENDADOS;
#   3) Formulário de novo agendamento.
# Este script é a referência de uso do módulo kdu9-relatorio.sh.
#
# DADOS (centralizados na pasta do script — portável entre clones KDu):
#   Agendamentos/kdu9-agenda.txt              -> AAAA-MM-DD [HH:MM] compromisso
#   Agendamentos/kdu9-agenda-concluidos.txt   -> linhas marcadas como feitas
#   Agendamentos/kdu9-agenda-reabertos.txt    -> passados que foram desmarcados
# Compatibilidade: se os arquivos antigos existirem em $HOME e os novos não,
# migra automaticamente na primeira execução.
# ===========================================================================
set -u

SELF_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
KDU_DIR="${KDU9_DIR:-$SELF_DIR}"
# PADRÃO DE RELATÓRIO: tema, cabeçalho, seções e janela vêm do módulo central.
KDU_RELATORIO="$KDU_DIR/kdu9-relatorio.sh"
[ -f "$KDU_RELATORIO" ] && . "$KDU_RELATORIO" 2>/dev/null || {
    echo "Falta $KDU_RELATORIO (padrão de relatórios do KDu9)." >&2; exit 1; }
# A agenda vive na pasta DESTE script (Agenda/Agendamentos), nao na raiz.
AGENDA_DIR="${KDU9_AGENDA_DIR:-$SELF_DIR/Agendamentos}"
AGENDA="${KDU9_AGENDA:-$AGENDA_DIR/kdu9-agenda.txt}"
FEITOS="${KDU9_AGENDA_FEITOS:-$AGENDA_DIR/kdu9-agenda-concluidos.txt}"
# Itens que já passaram ficam ticados pela data. Se o dono "desmarcar" um
# deles, a chave entra aqui para continuar aparecendo como NÃO feito.
ABERTOS="${KDU9_AGENDA_ABERTOS:-$AGENDA_DIR/kdu9-agenda-reabertos.txt}"
# Backups: uma cópia dos 3 arquivos antes de cada mudança (com data e hora).
BACKUPS_DIR="${KDU9_AGENDA_BACKUPS:-$AGENDA_DIR/Backups}"
_OLD_AGENDA="$HOME/.kdu9-agenda.txt"
_OLD_FEITOS="$HOME/.kdu9-agenda-concluidos.txt"

# Voz KDu9 (fonética central). Se falhar, o sistema segue funcionando.
KDU_FALAR=""
# Voz: usa a do pacote, a do sistema KDu9 ou a instalada no usuário.
for _kdu_voz in "$KDU_DIR/KDu9-Voz/kdu-falar.sh" \
                "/opt/Scripts/Progs/KDu9-Sw-Center/KDu9-Voz/kdu-falar.sh" \
                "$HOME/.local/share/kdu9/KDu9-Voz/kdu-falar.sh"; do
    if [ -f "$_kdu_voz" ]; then KDU_FALAR="$_kdu_voz"; . "$KDU_FALAR" 2>/dev/null; break; fi
done
fala() { command -v kdu_falar >/dev/null 2>&1 && kdu_falar "$1" 2>/dev/null || true; }

mkdir -p "$AGENDA_DIR" 2>/dev/null || true
# migra dados antigos do $HOME (clones/instalações antigas) sem perder nada
if [ ! -f "$AGENDA" ] && [ -f "$_OLD_AGENDA" ]; then
    cp -f "$_OLD_AGENDA" "$AGENDA" 2>/dev/null || true
fi
if [ ! -f "$FEITOS" ] && [ -f "$_OLD_FEITOS" ]; then
    cp -f "$_OLD_FEITOS" "$FEITOS" 2>/dev/null || true
fi
[ -f "$AGENDA" ] || : > "$AGENDA" 2>/dev/null || true
[ -f "$FEITOS" ] || : > "$FEITOS" 2>/dev/null || true
[ -f "$ABERTOS" ] || : > "$ABERTOS" 2>/dev/null || true
mkdir -p "$BACKUPS_DIR" 2>/dev/null || true

if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
    echo "KDu9 Agendar precisa de sessão gráfica." >&2
    exit 1
fi
if ! command -v yad >/dev/null 2>&1; then
    echo "yad não encontrado." >&2
    exit 1
fi

TMPDIR_A="$(mktemp -d /tmp/kdu9-agendar.XXXXXX 2>/dev/null)" || exit 1
trap 'rm -rf "$TMPDIR_A"' EXIT

# ---------------------------------------------------------------------------
# Limpeza / parsing — o arquivo antigo tem uma linha terminando em "|" (veio
# do formulário), então nada é comparado cru: tudo passa por aqui.
# ---------------------------------------------------------------------------
trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }

limpar_txt() {
    printf '%s' "$1" | sed 's/[[:space:]]*|$//; s/|/\//g; s/\t/ /g'
}

P_DATA=""; P_HORA=""; P_TXT=""; P_CHAVE=""; P_TS=0; P_N=0
parse_linha() {
    local linha="$(limpar_txt "$1")" d h t
    read -r d h t <<< "$linha"
    if [[ "$h" =~ ^[0-9][0-9]:[0-9][0-9]$ ]]; then
        P_DATA="$d"; P_HORA="$h"; P_TXT="$(trim "$t")"
    else
        P_DATA="$d"; P_HORA=""; P_TXT="$(trim "$h $t")"
    fi
    if [ -n "$P_HORA" ]; then
        P_CHAVE="$P_DATA $P_HORA $P_TXT"
        P_TS="$(date -d "$P_DATA $P_HORA" +%s 2>/dev/null || echo 0)"
    else
        P_CHAVE="$P_DATA $P_TXT"
        P_TS="$(date -d "$P_DATA 23:59" +%s 2>/dev/null || echo 0)"
    fi
}

# ---------------------------------------------------------------------------
# carregar — separa passadas/futuras e monta as linhas da lista
# ---------------------------------------------------------------------------
carregar() {
    local agora="$(date +%s)" linha marcado quando sit row n=0
    : > "$TMPDIR_A/pass"; : > "$TMPDIR_A/fut"
    while IFS= read -r linha || [ -n "$linha" ]; do
        [ -z "${linha//[[:space:]]/}" ] && continue
        n=$((n + 1)); P_N="$n"
        parse_linha "$linha"
        marcado=0
        grep -qxF "$P_CHAVE" "$FEITOS" 2>/dev/null && marcado=1
        [ "$P_TS" -lt "$agora" ] && marcado=1
        # desmarcado à mão vence a data (item passado volta a "não feito")
        grep -qxF "$P_CHAVE" "$ABERTOS" 2>/dev/null && marcado=0
        if [ "$P_TS" -lt "$agora" ]; then
            sit="JÁ PASSOU"
        else
            sit="AGENDADO"
        fi
        quando="$P_DATA"; [ -n "$P_HORA" ] && quando="$quando $P_HORA"
        if [ "$marcado" = 1 ]; then
            row="$P_N|☑|$quando|TICADO|$P_TXT"
        else
            row="$P_N|☐|$quando|AGENDADO|$P_TXT"
        fi
        if [ "$P_TS" -lt "$agora" ]; then
            printf '%s\t%s\n' "$P_TS" "$row" >> "$TMPDIR_A/pass"
        else
            printf '%s\t%s\n' "$P_TS" "$row" >> "$TMPDIR_A/fut"
        fi
    done < "$AGENDA"
}

# ---------------------------------------------------------------------------
# Relatório montado exclusivamente com as funções de kdu9-relatorio.sh
# (referência para todas as telas do KDu9).
# ---------------------------------------------------------------------------
relatorio_text() {
    local out="$1" n_pass n_fut ts row id marca quando sit txt
    n_pass="$(wc -l < "$TMPDIR_A/pass")"
    n_fut="$(wc -l < "$TMPDIR_A/fut")"

    kdu_rel_cabecalho "$out" "KDu9 • Agendar — Meus compromissos" \
        "$(date '+%d/%m/%Y %H:%M:%S')   •   $KDU_DIR"

    kdu_rel_secao "$out" "TICADOS — já passados ou marcados como feitos" \
        "$n_pass" "QUANDO" "COMPROMISSO"
    if [ "$n_pass" -gt 0 ]; then
        while IFS=$'\t' read -r ts row; do
            IFS='|' read -r id marca quando sit txt <<< "$row"
            kdu_rel_linha "$out" "$marca" "$quando" "$txt"
        done < <(sort -n "$TMPDIR_A/pass")
    else
        kdu_rel_vazio "$out" "(nenhum compromisso ticado)"
    fi

    kdu_rel_secao "$out" "AGENDADOS — o que ainda está por vir" \
        "$n_fut" "QUANDO" "COMPROMISSO"
    if [ "$n_fut" -gt 0 ]; then
        while IFS=$'\t' read -r ts row; do
            IFS='|' read -r id marca quando sit txt <<< "$row"
            kdu_rel_linha "$out" "$marca" "$quando" "$txt"
        done < <(sort -n "$TMPDIR_A/fut")
    else
        kdu_rel_vazio "$out" "(nenhum compromisso agendado)"
    fi

    kdu_rel_rodape "$out" "$n_pass ticado(s) e $n_fut agendado(s)." \
        "Agenda     : $AGENDA" \
        "Concluídos : $FEITOS" \
        "Botões: novo / marcar / desmarcar / excluir / ouvir / apresentação / backups."
}

# ---------------------------------------------------------------------------
# Linhas das telas de ação (marcar / desmarcar / excluir).
# IMPORTANTE: o yad lê a lista do stdin com UM CAMPO POR LINHA — o "|" só
# separa campos na SAÍDA. Era esse o motivo da tela "toda fora": cada linha
# com "Nº|marca|data|texto" virava UMA célula só e o resto entrava deslocado.
# Cada item gera 3 linhas: [caixa] / Nº / texto alinhado como no relatório.
# Os títulos ▓▓ TICADOS / ▓▓ AGENDADOS também são linhas de 3 campos (com o
# Nº vazio): o yad não tem cabeçalho de seção, então eles aparecem na lista.
# A ORDEM é pelo Nº (linha da agenda), a mesma que as ações usam no arquivo.
# ---------------------------------------------------------------------------
selecao_linhas() { # $1 = feito | abrir | excluir
    local modo="$1" grupo titulo id marca quando sit txt achou
    for grupo in "$TMPDIR_A/pass" "$TMPDIR_A/fut"; do
        [ -s "$grupo" ] || continue
        case "$grupo" in
            */pass) titulo="TICADOS — já passados ou marcados como feitos" ;;
            *)      titulo="AGENDADOS — o que ainda está por vir" ;;
        esac
        achou=0
        while IFS='|' read -r id marca quando sit txt; do
            case "$modo" in
                feito)  # só o que aparece DESMARCADO na tela
                    [ "$marca" = "☐" ] || continue ;;
                abrir)  # tudo o que aparece TICADO, inclusive os já passados
                    [ "$marca" = "☑" ] || continue ;;
            esac
            if [ "$achou" -eq 0 ]; then
                printf 'FALSE\n\n  ▓▓ %s\n' "$titulo"
            fi
            achou=1
            printf 'FALSE\n%s\n  %-*s %-*s %s\n' \
                "$id" "$KDU9_REL_W1" "$marca" "$KDU9_REL_W2" "$quando" "$txt"
        done < <(sort -t'|' -k1,1n "$grupo" | cut -f2-)
    done
}

# ---------------------------------------------------------------------------
# Apresentação do sistema
# ---------------------------------------------------------------------------
apresentar() {
    local rc=0
    cat > "$TMPDIR_A/apresentacao.txt" <<TXT
==================================================================
        KDu9 AGENDAR — seus compromissos em um só lugar
==================================================================

O QUE É
  Um sistema de agenda do Linux KDu9. Guarda data, hora e
  compromisso, e fala em voz alta quando você cria, marca ou
  exclui um item.

COMO ABRIR
  • Ícone "KDu9 Agendar" na área de trabalho;
  • comando falado: "agendar";
  • terminal: kdu9-agendar.sh
  (o script fica em /opt/Scripts/Progs/KDu9-Sw-Center/)

OS DOIS BLOCOS DA TELA
  ☑ TICADOS   — compromissos que já passaram ou que você
                marcou como feitos.
  ☐ AGENDADOS — compromissos com data/hora no futuro.

O QUE VOCÊ PODE FAZER
  1. Novo agendamento — data, hora opcional e descrição;
  2. Marcar como feito — abre a lista no mesmo estilo desta tela, com
               caixa de marcação: marque um ou vários e confirme;
  3. Desmarcar — mesma lista, mostrando só os ticados, para devolver
               um ou vários para "agendado";
  4. Excluir — abre a lista de compromissos no mesmo estilo desta
               tela, com uma caixa de marcação em cada linha: marque
               os que quer tirar, clique em Excluir e confirme;
  5. Ouvir agenda — lê o resumo em voz alta;
  6. Backups — guarda uma cópia dos dados antes de cada mudança e
               permite restaurar uma cópia antiga.

ONDE OS DADOS FICAM
  Agenda     : $AGENDA_DIR/kdu9-agenda.txt
  Concluídos : $AGENDA_DIR/kdu9-agenda-concluidos.txt
  Reabertos  : $AGENDA_DIR/kdu9-agenda-reabertos.txt
  Backups    : $AGENDA_DIR/Backups/
TXT
    while :; do
        yad --text-info --title="KDu9 Agendar — Apresentação" \
            --window-icon="appointment-new" --center --width=650 --height=470 \
            --filename="$TMPDIR_A/apresentacao.txt" \
            --button="Entrar na agenda:0" --button="Ouvir apresentação:2" \
            --button="Fechar:1" 2>/dev/null
        rc=$?
        if [ "$rc" = 2 ]; then
            fala "Este e o KDu9 Agendar. Ele mostra os compromissos ticados, que ja passaram, e os agendados. Voce pode criar, marcar, desmarcar, excluir e ouvir a agenda."
            continue
        fi
        break
    done
    [ "$rc" -eq 0 ]
}

# ---------------------------------------------------------------------------
# Ações sobre um item (ID = número da linha na agenda)
# ---------------------------------------------------------------------------
# Marca/desmarca VÁRIOS itens de uma vez (IDs separados por espaço).
marcar_ids() { # $1 = feito | abrir   $2 = "3 7 9"
    local modo="$1" ids="$2" id n=0 linha tmp="$TMPDIR_A/feitos.novo" tmpa="$TMPDIR_A/abertos.novo" juntos=""
    local agora="$(date +%s)"
    local -a sel=() nomes=()
    for id in $ids; do
        [[ "$id" =~ ^[0-9]+$ ]] && [ "$id" -gt 0 ] || continue
        case " ${sel[*]} " in *" $id "*) continue ;; esac
        sel+=("$id")
    done
    if [ "${#sel[@]}" -eq 0 ]; then
        fala "Nenhum compromisso foi marcado."
        return 0
    fi
    snapshot_agenda
    while IFS= read -r linha || [ -n "$linha" ]; do
        [ -z "${linha//[[:space:]]/}" ] && continue
        n=$((n + 1))
        case " ${sel[*]} " in *" $n "*) ;; *) continue ;; esac
        parse_linha "$linha"
        nomes+=("$P_TXT")
        if [ "$modo" = "feito" ]; then
            grep -qxF "$P_CHAVE" "$FEITOS" 2>/dev/null || \
                printf '%s\n' "$P_CHAVE" >> "$FEITOS"
            # se tinha sido desmarcado à mão, volta a ser feito
            if grep -qxF "$P_CHAVE" "$ABERTOS" 2>/dev/null; then
                grep -vxF "$P_CHAVE" "$ABERTOS" > "$tmpa" 2>/dev/null || true
                mv -f "$tmpa" "$ABERTOS" 2>/dev/null || true
            fi
        else
            if grep -qxF "$P_CHAVE" "$FEITOS" 2>/dev/null; then
                grep -vxF "$P_CHAVE" "$FEITOS" > "$tmp" 2>/dev/null || true
                mv -f "$tmp" "$FEITOS" 2>/dev/null || true
            fi
            # item já passado: sem isso ele voltaria a ficar ticado pela data
            if [ "$P_TS" -lt "$agora" ]; then
                grep -qxF "$P_CHAVE" "$ABERTOS" 2>/dev/null || \
                    printf '%s\n' "$P_CHAVE" >> "$ABERTOS"
            fi
        fi
    done < "$AGENDA"
    for id in "${nomes[@]}"; do
        [ -n "$juntos" ] && juntos="$juntos; "
        juntos="$juntos$id"
    done
    if [ "${#nomes[@]}" -eq 0 ]; then
        fala "Não encontrei os compromissos na agenda."
    elif [ "$modo" = "feito" ]; then
        if [ "${#nomes[@]}" -eq 1 ]; then
            fala "Marcado como feito: ${nomes[0]}."
        else
            fala "Marcados como feitos ${#nomes[@]}: $juntos."
        fi
    else
        if [ "${#nomes[@]}" -eq 1 ]; then
            fala "Desmarcado: ${nomes[0]}."
        else
            fala "Desmarcados ${#nomes[@]}: $juntos."
        fi
    fi
}

# Exclui uma LISTA de itens (IDs separados por espaço) de uma só vez.
# Remove também as chaves correspondentes dos concluídos. Fala uma vez só
# no final (antes, cada item falava sozinho e ficava repetitivo).
excluir_ids() {
    local ids="$1" tmp="$TMPDIR_A/agenda.novo" tmpf="$TMPDIR_A/feitos.novo" tmpa="$TMPDIR_A/abertos.novo"
    local id n=0 linha chaves="$TMPDIR_A/chaves-excluir.txt" juntos=""
    local -a sel=() nomes=()
    for id in $ids; do
        [[ "$id" =~ ^[0-9]+$ ]] && [ "$id" -gt 0 ] || continue
        case " ${sel[*]} " in *" $id "*) continue ;; esac   # sem repetidos
        sel+=("$id")
    done
    if [ "${#sel[@]}" -eq 0 ]; then
        fala "Nenhum compromisso foi marcado."
        return 0
    fi
    : > "$chaves"
    while IFS= read -r linha || [ -n "$linha" ]; do
        [ -z "${linha//[[:space:]]/}" ] && continue
        n=$((n + 1))
        for id in "${sel[@]}"; do
            if [ "$n" -eq "$id" ]; then
                parse_linha "$linha"
                printf '%s\n' "$P_CHAVE" >> "$chaves"
                nomes+=("$P_TXT")
                break
            fi
        done
    done < "$AGENDA"
    # apaga tudo numa passada só (preserva linhas em branco, mantém numeração)
    snapshot_agenda
    awk -v lista="${sel[*]}" '
        BEGIN { n = split(lista, a, " "); for (i = 1; i <= n; i++) fora[a[i]] = 1 }
        /^[[:space:]]*$/ { print; next }
        { c++; if (!(c in fora)) print }
    ' "$AGENDA" > "$tmp" || { fala "Não consegui preparar a exclusão."; return 0; }
    if ! mv -f "$tmp" "$AGENDA" 2>/dev/null; then
        rm -f "$tmp"
        fala "Não consegui salvar a agenda."
        return 0
    fi
    if [ -s "$chaves" ]; then
        if [ -s "$FEITOS" ]; then
            grep -vxF -f "$chaves" "$FEITOS" > "$tmpf" 2>/dev/null || true
            mv -f "$tmpf" "$FEITOS" 2>/dev/null || true
        fi
        if [ -s "$ABERTOS" ]; then
            grep -vxF -f "$chaves" "$ABERTOS" > "$tmpa" 2>/dev/null || true
            mv -f "$tmpa" "$ABERTOS" 2>/dev/null || true
        fi
    fi
    for id in "${nomes[@]}"; do
        [ -n "$juntos" ] && juntos="$juntos; "
        juntos="$juntos$id"
    done
    if [ "${#nomes[@]}" -eq 1 ]; then
        fala "Excluído: ${nomes[0]}."
    else
        fala "Excluídos ${#nomes[@]} compromissos: $juntos."
    fi
}

# ---------------------------------------------------------------------------
# BACKUP — antes de qualquer mudança, guarda os 3 arquivos numa pasta com a
# data e a hora. Não guarda de novo se nada mudou. Depois de 30 dias os
# arquivos antigos são compactados (.gz) para não crescerem à toa.
# ---------------------------------------------------------------------------
assinatura_dados() {
    { cat "$AGENDA" 2>/dev/null; echo '---'
      cat "$FEITOS" 2>/dev/null; echo '---'
      cat "$ABERTOS" 2>/dev/null; } | md5sum | cut -d' ' -f1
}

snapshot_agenda() {
    local sig dia hora base n=1
    sig="$(assinatura_dados)"
    [ -f "$BACKUPS_DIR/.ultimo.md5" ] && \
        [ "$(cat "$BACKUPS_DIR/.ultimo.md5" 2>/dev/null)" = "$sig" ] && return 0
    dia="$(date +%Y-%m-%d)"; hora="$(date +%H%M%S)"
    mkdir -p "$BACKUPS_DIR/$dia" 2>/dev/null || return 0
    base="$BACKUPS_DIR/$dia/$hora"
    while [ -e "$base-agenda.txt" ] || [ -e "$base-agenda.txt.gz" ]; do
        n=$((n + 1)); base="$BACKUPS_DIR/$dia/$hora-$n"
    done
    cp -f "$AGENDA"  "$base-agenda.txt"     2>/dev/null || true
    cp -f "$FEITOS"  "$base-concluidos.txt" 2>/dev/null || true
    cp -f "$ABERTOS" "$base-reabertos.txt"  2>/dev/null || true
    printf '%s\n' "$sig" > "$BACKUPS_DIR/.ultimo.md5" 2>/dev/null || true
}

compactar_backups() { # .gz nos arquivos com mais de 30 dias (roda ao abrir)
    [ -d "$BACKUPS_DIR" ] || return 0
    find "$BACKUPS_DIR" -mindepth 2 -maxdepth 2 -type f -mtime +30 \
        ! -name '*.gz' ! -name '.*' -exec gzip -9 -q {} + 2>/dev/null || true
    # arquivo grande (agenda muito cheia) também compacta, mesmo novo
    find "$BACKUPS_DIR" -mindepth 2 -maxdepth 2 -type f -size +256k \
        ! -name '*.gz' ! -name '.*' -exec gzip -9 -q {} + 2>/dev/null || true
}

ler_bk() { # cat que entende .gz
    case "$1" in
        *.gz) gzip -cd -- "$1" 2>/dev/null ;;
        *)    cat -- "$1" 2>/dev/null ;;
    esac
}

ler_bk_um() { # $1 = base  $2 = sufixo  (imprime o conteúdo, com ou sem .gz)
    if [ -f "$1-$2" ]; then ler_bk "$1-$2"
    elif [ -f "$1-$2.gz" ]; then ler_bk "$1-$2.gz"
    fi
}

conta_bk() { # $1 = base, $2 = sufixo (agenda.txt, concluidos.txt) -> nº de itens
    local f="$1-$2"
    if [ -f "$f" ]; then grep -cve '^[[:space:]]*$' "$f" 2>/dev/null || true
    elif [ -f "$f.gz" ]; then gzip -cd -- "$f.gz" 2>/dev/null | grep -cve '^[[:space:]]*$' || true
    else echo 0; fi
}

# Lista os backups do mais novo para o mais antigo:
#   base<TAB>data/hora<TAB>conteúdo
listar_backups() {
    [ -d "$BACKUPS_DIR" ] || return 0
    find "$BACKUPS_DIR" -mindepth 2 -maxdepth 2 -type f \
        \( -name '*-agenda.txt' -o -name '*-agenda.txt.gz' \) 2>/dev/null |
    while IFS= read -r f; do
        base="" dia="" hora="" rotulo="" n_a="" n_f=""
        case "$f" in
            *.gz) base="${f%.gz}"; base="${base%-agenda.txt}" ;;
            *)    base="${f%-agenda.txt}" ;;
        esac
        dia="$(basename "$(dirname "$base")")"
        hora="$(basename "$base")"
        case "$hora" in
            [0-9][0-9][0-9][0-9][0-9][0-9])
                hora="${hora:0:2}:${hora:2:2}:${hora:4:2}" ;;
            [0-9][0-9][0-9][0-9][0-9][0-9]-*)
                hora="${hora:0:2}:${hora:2:2}:${hora:4:2} (${hora:7})" ;;
        esac
        n_a="$(conta_bk "$base" agenda.txt)"
        n_f="$(conta_bk "$base" concluidos.txt)"
        printf '%s\t%s %s\t%s compromisso(s) • %s ticado(s)\n' \
            "$base" "$dia" "$hora" "$n_a" "$n_f"
    done | sort -r
}

copiar_backup() { # $1 = origem (txt ou .gz)   $2 = destino
    local src="$1" dst="$2" tmp="$TMPDIR_A/backup-restaurar.tmp"
    case "$src" in
        *.gz) gzip -cd -- "$src" > "$tmp" 2>/dev/null || return 1 ;;
        *)    cp -f "$src" "$tmp" 2>/dev/null || return 1 ;;
    esac
    mv -f "$tmp" "$dst" 2>/dev/null
}

restaurar_um() { # $1 = base  $2 = sufixo  $3 = destino  (faltou = esvazia)
    if [ -f "$1-$2" ]; then
        copiar_backup "$1-$2" "$3" || return 1
    elif [ -f "$1-$2.gz" ]; then
        copiar_backup "$1-$2.gz" "$3" || return 1
    else
        : > "$3" 2>/dev/null || return 1
    fi
}

restaurar_backup() {
    local lista="$TMPDIR_A/backups.txt" conf="$TMPDIR_A/restaurar-conf.txt"
    local out rc base rotulo conteudo dia hora n_a presente quando cabeca

    listar_backups > "$lista"
    if [ ! -s "$lista" ]; then
        fala "Ainda não há backups para restaurar."
        return 0
    fi

    cabeca="$KDU9_REL_LINHA
  KDu9 • Agendar — Restaurar backup
  $(date '+%d/%m/%Y %H:%M:%S')   •   $KDU_DIR
$KDU9_REL_LINHA
  Escolha uma cópia e clique em Restaurar. A agenda atual é
  guardada em Backups antes de ser substituída."

    # monta 3 campos por linha: rótulo / conteúdo / base (coluna escondida)
    : > "$TMPDIR_A/backups-yad.txt"
    while IFS=$'\t' read -r base rotulo conteudo; do
        printf '%s\n%s\n%s\n' "$rotulo" "$conteudo" "$base" \
            >> "$TMPDIR_A/backups-yad.txt"
    done < "$lista"

    out="$(yad --list --title="KDu9 • Agendar — Restaurar backup" \
        --window-icon="${KDU9_REL_ICON:-appointment-new}" --center \
        --width="${KDU9_REL_LARGURA_PX:-900}" --height=560 \
        --fontname="${KDU9_REL_FONTE:-Monospace 10}" \
        --text="$cabeca" \
        --column="QUANDO" --column="O QUE TINHA" --column="Caminho" \
        --hide-column=3 --print-column=3 --expand-column=2 \
        --button="Restaurar!gtk-apply:0" --button="Cancelar!gtk-cancel:1" \
        < "$TMPDIR_A/backups-yad.txt" 2>/dev/null)"
    rc=$?
    [ "$rc" -eq 0 ] || return 0
    base="$(printf '%s' "$out" | head -n1 | cut -d'|' -f1)"
    [ -n "$base" ] && [ -d "$(dirname "$base")" ] || {
        fala "Não consegui identificar o backup escolhido."; return 0; }

    dia="$(basename "$(dirname "$base")")"
    hora="$(basename "$base")"
    case "$hora" in
        [0-9][0-9][0-9][0-9][0-9][0-9])
            hora="${hora:0:2}:${hora:2:2}:${hora:4:2}" ;;
        [0-9][0-9][0-9][0-9][0-9][0-9]-*)
            hora="${hora:0:2}:${hora:2:2}:${hora:4:2} (${hora:7})" ;;
    esac
    n_a="$(conta_bk "$base" agenda.txt)"

    # Prévia no estilo do relatório
    kdu_rel_cabecalho "$conf" "KDu9 • Agendar — Restaurar backup" \
        "$dia $hora   •   $KDU_DIR"
    kdu_rel_secao "$conf" "CONTEÚDO DO BACKUP" "$n_a" "QUANDO" "COMPROMISSO"
    if [ "$n_a" -gt 0 ]; then
        while IFS= read -r presente; do
            [ -z "${presente//[[:space:]]/}" ] && continue
            parse_linha "$presente"
            quando="$P_DATA"; [ -n "$P_HORA" ] && quando="$quando $P_HORA"
            kdu_rel_linha "$conf" "•" "$quando" "$P_TXT"
        done < <(ler_bk_um "$base" agenda.txt)
    fi
    kdu_rel_rodape "$conf" "Restaurar a cópia de $dia $hora." \
        "A agenda atual será guardada em Backups antes." \
        "Clique em Sim, restaurar para confirmar."

    kdu_rel_mostrar "$conf" "KDu9 • Agendar — Confirmar restauração" \
        --button="Sim, restaurar!gtk-ok:0" --button="Cancelar!gtk-cancel:1" || return 0

    snapshot_agenda   # preserva o estado atual antes de sobrescrever
    restaurar_um "$base" agenda.txt     "$AGENDA"  || { fala "Não consegui restaurar a agenda."; return 0; }
    restaurar_um "$base" concluidos.txt "$FEITOS"  || true
    restaurar_um "$base" reabertos.txt  "$ABERTOS" || true
    fala "Backup de $dia $hora restaurado."
}

novo_agendamento() {
    local form data hora txt hoje="$(date +%Y-%m-%d)"
    form="$(yad --form --title="KDu9 — Novo agendamento" --center --width=460 \
        --field="Data (AAAA-MM-DD):" "$hoje" \
        --field="Hora (HH:MM, pode deixar vazio):" "" \
        --field="Compromisso:" "" \
        --button="Agendar:0" --button="Cancelar:1" 2>/dev/null)" || return 0
    data="$(trim "$(printf '%s' "$form" | cut -d'|' -f1)")"
    hora="$(trim "$(printf '%s' "$form" | cut -d'|' -f2)")"
    txt="$(trim "$(printf '%s' "$form" | cut -d'|' -f3-)")"
    txt="${txt//|//}"
    [ -n "$data" ] && [ -n "$txt" ] || return 0
    if ! date -d "$data" +%Y-%m-%d >/dev/null 2>&1; then
        yad --error --title="KDu9 Agendar" --text="Data inválida: $data" 2>/dev/null
        fala "Data invalida."
        return 0
    fi
    if [ -n "$hora" ] && ! date -d "$data $hora" +%H:%M >/dev/null 2>&1; then
        yad --error --title="KDu9 Agendar" --text="Hora inválida: $hora" 2>/dev/null
        fala "Hora invalida."
        return 0
    fi
    if [ -n "$hora" ]; then
        snapshot_agenda
        printf '%s %s %s\n' "$data" "$hora" "$txt" >> "$AGENDA"
    else
        snapshot_agenda
        printf '%s %s\n' "$data" "$txt" >> "$AGENDA"
    fi
    fala "Agendado: $txt, para $data $hora."
}

ouvir_agenda() {
    local n_pass="$(wc -l < "$TMPDIR_A/pass")" n_fut="$(wc -l < "$TMPDIR_A/fut")"
    local prox=""
    [ -s "$TMPDIR_A/fut" ] && prox="$(sort -n "$TMPDIR_A/fut" | head -1 | cut -f2- | cut -d'|' -f3-5 | tr '|' ' ')"
    fala "Você tem $n_pass compromissos ticados, que ja passaram, e $n_fut agendados."
    [ -n "$prox" ] && fala "O proximo e: $prox."
}

# ---------------------------------------------------------------------------
# TELA DE AÇÃO — o MESMO estilo da tela "Relatório de compromissos": mesmo
# tema, mesma fonte monoespaçada, mesmo cabeçalho ══ e mesma linha alinhada
# de cada compromisso. A única diferença é a caixa de marcação à esquerda:
# tudo começa desmarcado, você marca um ou vários e confirma num resumo
# igual ao relatório. Serve para marcar como feito, desmarcar e excluir.
# ---------------------------------------------------------------------------
selecionar_varios() { # $1 = feito | abrir | excluir
    local acao="$1" linhas="$TMPDIR_A/sel-linhas.txt" conf="$TMPDIR_A/sel-conf.txt"
    local titulo instrucao secao confirmar out rc linha id quando sit txt row ts cabeca
    local -a sel=()

    case "$acao" in
        feito)
            titulo="Marcar como feito"
            secao="SERÃO MARCADOS COMO FEITOS"
            instrucao="Marque os compromissos que já foram feitos e clique em Marcar."
            confirmar="Sim, marcar" ;;
        abrir)
            titulo="Desmarcar"
            secao="VOLTARÃO PARA AGENDADOS"
            instrucao="Marque os compromissos ticados que devem voltar a ficar agendados."
            confirmar="Sim, desmarcar" ;;
        *)
            titulo="Excluir"
            secao="SERÃO EXCLUÍDOS"
            instrucao="Marque os compromissos que deseja excluir. Nada é apagado sem confirmação."
            confirmar="Sim, excluir" ;;
    esac

    selecao_linhas "$acao" > "$linhas"
    if [ ! -s "$linhas" ]; then
        case "$acao" in
            feito) fala "Todos os compromissos já estão ticados." ;;
            abrir) fala "Não há compromissos ticados para desmarcar." ;;
            *)     fala "Nenhum compromisso para excluir." ;;
        esac
        return 0
    fi

    cabeca="$KDU9_REL_LINHA
  KDu9 • Agendar — $titulo
  $(date '+%d/%m/%Y %H:%M:%S')   •   $KDU_DIR
$KDU9_REL_LINHA
  $instrucao"

    out="$(yad --list --checklist \
        --title="KDu9 • Agendar — $titulo" \
        --window-icon="${KDU9_REL_ICON:-appointment-new}" --center \
        --width="${KDU9_REL_LARGURA_PX:-980}" --height=620 \
        --fontname="${KDU9_REL_FONTE:-Monospace 10}" \
        --text="$cabeca" \
        --column="Marcar" --column="Nº:55" --column="Compromisso" \
        --print-column=2 --expand-column=3 --ellipsize=end \
        --button="$titulo!gtk-ok:0" --button="Cancelar!gtk-cancel:1" \
        < "$linhas" 2>/dev/null)"
    rc=$?
    [ "$rc" -eq 0 ] || return 0

    # com --print-column=2 o yad devolve só a coluna Nº ("3|") de cada
    # linha marcada — não depende de interpretar o texto do compromisso.
    while IFS= read -r linha || [ -n "$linha" ]; do
        id="$(printf '%s' "$linha" | cut -d'|' -f1 | tr -cd '0-9')"
        [ -n "$id" ] && sel+=("$id")
    done <<< "$out"

    if [ "${#sel[@]}" -eq 0 ]; then
        fala "Nenhum compromisso foi marcado."
        return 0
    fi

    # Confirmação no mesmo estilo do relatório, mostrando o que vai mudar
    kdu_rel_cabecalho "$conf" "KDu9 • Agendar — $titulo" \
        "$(date '+%d/%m/%Y %H:%M:%S')   •   $KDU_DIR"
    kdu_rel_secao "$conf" "$secao" "${#sel[@]}" "QUANDO" "COMPROMISSO"
    for ts in "$TMPDIR_A/pass" "$TMPDIR_A/fut"; do
        [ -s "$ts" ] || continue
        while IFS=$'\t' read -r _ row; do
            IFS='|' read -r id _ quando sit txt <<< "$row"
            case " ${sel[*]} " in
                *" $id "*) kdu_rel_linha "$conf" "☑" "$quando" "$txt" ;;
            esac
        done < <(sort -n "$ts")
    done
    kdu_rel_rodape "$conf" "${#sel[@]} compromisso(s) selecionado(s)." \
        "Nada foi alterado ainda. Confirme para aplicar."

    kdu_rel_mostrar "$conf" "KDu9 • Agendar — Confirmar $titulo" \
        --button="$confirmar!gtk-ok:0" --button="Cancelar!gtk-cancel:1" || return 0

    case "$acao" in
        excluir) excluir_ids "${sel[*]}" ;;
        *)       marcar_ids "$acao" "${sel[*]}" ;;
    esac
}

# ---------------------------------------------------------------------------
# Tela principal = RELATÓRIO (padrão do Resgate do GRUB). O botão executa a
# ação numa janelinha separada e volta para o relatório atualizado.
# ---------------------------------------------------------------------------
# backup inicial + compactação dos antigos (silencioso, ao abrir)
[ -f "$BACKUPS_DIR/.ultimo.md5" ] || snapshot_agenda
compactar_backups

# "--relatorio" abre direto no relatório (útil para ver a lista sem a apresentação)
[ "${1:-}" = "--relatorio" ] || apresentar || exit 0

while :; do
    carregar
    relatorio_text "$TMPDIR_A/relatorio.txt"
    kdu_rel_mostrar "$TMPDIR_A/relatorio.txt" \
        "KDu9 • Agendar — Relatório de compromissos" \
        --width=1040 \
        --button="Novo agendamento:2" --button="Marcar como feito:3" \
        --button="Desmarcar:4" --button="Excluir:5" \
        --button="Ouvir agenda:6" --button="Apresentação:7" \
        --button="Backups:8" \
        --button="Fechar!gtk-close:1"
    rc=$?
    case "$rc" in
        2) novo_agendamento ;;
        3) selecionar_varios feito ;;
        4) selecionar_varios abrir ;;
        5) selecionar_varios excluir ;;
        6) ouvir_agenda ;;
        7) apresentar || break ;;
        8) restaurar_backup ;;
        *) break ;;
    esac
done
exit 0
