#!/usr/bin/env bash
# ===========================================================================
# KDu9 Agendar — agenda falada do Linux KDu9 (versão centralizada)
# ---------------------------------------------------------------------------
# Módulo de voz: carrega as funções kdu_falar, kdu_quando_falado e kdu_data_falada
# ---------------------------------------------------------------------------
source /opt/Scripts/Progs/KDu9-Sw-Center/KDu9-Voz/kdu-falar.sh 2>/dev/null || true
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
#   3) Formulário de novo agendamento;
#   4) Editor de um agendamento existente (data, hora e texto) — criado
#      depois de um caso real: escrever errado na recepção e ter de
#      corrigir à mão no arquivo.
# Este script é a referência de uso do módulo kdu9-relatorio.sh.
#
# ONDE OS DADOS FICAM (a tela mostra sempre o caminho em uso):
#   a) na pasta do script, se ela for gravável — vale para todos os usuários:
#        <pasta deste script>/Agendamentos/
#   b) se a pasta do programa for somente leitura (ISO: /opt é read-only),
#      passa sozinha para a pasta de quem usa:
#        ~/.local/share/kdu9/Agenda/Agendamentos/
#   A escolha aparece na apresentação e no rodapé do relatório.
#   Agendamentos/kdu9-agenda.txt              -> AAAA-MM-DD [HH:MM] compromisso
#   Agendamentos/kdu9-agenda-concluidos.txt   -> linhas marcadas como feitas
#   Agendamentos/kdu9-agenda-reabertos.txt    -> passados que foram desmarcados
# Compatibilidade: se os arquivos antigos existirem em $HOME e os novos não,
# migra automaticamente na primeira execução.
# ===========================================================================
set -u

SELF_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
KDU_DIR="/opt/Scripts/Progs/KDu9-Sw-Center"
# PADRÃO DE RELATÓRIO: tema, cabeçalho, seções e janela vêm do módulo central.
KDU_RELATORIO="$KDU_DIR/kdu9-relatorio.sh"
[ -f "$KDU_RELATORIO" ] && . "$KDU_RELATORIO" 2>/dev/null || {
    echo "Falta $KDU_RELATORIO (padrão de relatórios do KDu9)." >&2; exit 1; }
# A agenda vive na pasta DESTE script (Agenda/Agendamentos), nao na raiz.
AGENDA_DIR="${KDU9_AGENDA_DIR:-$SELF_DIR/Agendamentos}"
# ONDE OS DADOS FICAM — o dono pediu que isso apareça na tela, sem dúvida:
# aqui decidimos uma vez e as telas mostram $AGENDA_DIR + $AGENDA_MODO.
if mkdir -p "$AGENDA_DIR" 2>/dev/null && [ -w "$AGENDA_DIR" ]; then
    case "$AGENDA_DIR" in
        "$HOME"/*) AGENDA_MODO="pasta do programa, dentro da sua conta" ;;
        *)         AGENDA_MODO="pasta do programa (todos os usuários deste computador)" ;;
    esac
else
    # Na ISO o /opt é somente leitura para o usuário comum. Nesse caso os
    # compromissos vão para a home de quem está usando (nada de erro de
    # permissão) — e a tela avisa que mudou de lugar.
    AGENDA_DIR="$HOME/.local/share/kdu9/Agenda/Agendamentos"
    AGENDA_MODO="somente sua conta (a pasta do programa é somente leitura)"
    mkdir -p "$AGENDA_DIR" 2>/dev/null || true
fi
AGENDA="${KDU9_AGENDA:-$AGENDA_DIR/kdu9-agenda.txt}"
FEITOS="${KDU9_AGENDA_FEITOS:-$AGENDA_DIR/kdu9-agenda-concluidos.txt}"
# Itens que já passaram ficam ticados pela data. Se o dono "desmarcar" um
# deles, a chave entra aqui para continuar aparecendo como NÃO feito.
ABERTOS="${KDU9_AGENDA_ABERTOS:-$AGENDA_DIR/kdu9-agenda-reabertos.txt}"
# Backups: uma cópia dos 3 arquivos antes de cada mudança (com data e hora).
BACKUPS_DIR="${KDU9_AGENDA_BACKUPS:-$AGENDA_DIR/Backups}"
# Lembretes: o vigia que insiste até o compromisso ser resolvido. A config
# fica na pasta do usuário (o app só a lê; quem escreve é a tela Lembretes).
LEMBRETE_SH="$SELF_DIR/kdu9-agenda-lembrete.sh"
LEMBRETE_CONF="$HOME/.config/kdu9/agenda-lembrete.conf"
LEMBRETE_ATIVO=1
LEMBRETE_INTERVALO=600
LEMBRETE_INTERVALO_LONGO=1800
LEMBRETE_SILENCIO_INI=22
LEMBRETE_SILENCIO_FIM=7
LEMBRETE_MAX_HORAS=48
[ -r "$LEMBRETE_CONF" ] && . "$LEMBRETE_CONF" 2>/dev/null || true
_OLD_AGENDA="$HOME/.kdu9-agenda.txt"
_OLD_FEITOS="$HOME/.kdu9-agenda-concluidos.txt"

# Voz KDu9 (fonética central). Se falhar, o sistema segue funcionando.
KDU_FALAR="$KDU_DIR/KDu9-Voz/kdu-falar.sh"
[ -f "$KDU_FALAR" ] && . "$KDU_FALAR" 2>/dev/null || true
# Fala com fallback portátil: usa a voz oficial (Cadu/Piper) quando existe;
# se o Cadu não estiver instalado (ex.: quem baixou só a Agenda em outro
# Linux), cai no espeak-ng / espeak / spd-say nativo — assim nunca fica muda.
fala() {
    local _txt="${1:-}"
    [ -n "$_txt" ] || return 0
    # A agenda guarda a data em ISO (2026-12-04). O motor de voz lê o hífen
    # como "menos" ("dois mil... menos doze menos zero quatro"). Aqui a data
    # vira ordem brasileira (04/12/2026), a hora vira fala natural (09:00 →
    # 9 horas) e entram pausas entre data, horário e compromisso. Também vale
    # para o fallback nativo, caso o Cadu não esteja instalado.
    if declare -F kdu_quando_falado >/dev/null 2>&1; then
        _txt="$(kdu_quando_falado "$_txt")"
    elif declare -F kdu_data_falada >/dev/null 2>&1; then
        _txt="$(kdu_data_falada "$_txt")"
    fi
    if command -v kdu_falar >/dev/null 2>&1 && kdu_falar "$_txt" 2>/dev/null; then
        return 0
    fi
    # fallback nativo em segundo plano (não trava a tela da agenda)
    if command -v espeak-ng >/dev/null 2>&1; then
        ( # Voz 2 (a que o KDu usava antes do Cadu): MBROLA br1, s150/p40.
          # Sem MBROLA o espeak-ng retorna erro e cai no pt-br.
          for _vz in mb-br1 brazil-mbrola-1; do
              espeak-ng -v "$_vz" -s 150 -p 40 "$_txt" 2>/dev/null && exit 0
          done
          # Sem MBROLA: pt-br nativo, mais pausado (menos atropelado).
          for _vz in pt-br pt; do
              espeak-ng -v "$_vz" -s 140 -p 45 -g 4 "$_txt" 2>/dev/null && exit 0
          done ) &
        return 0
    fi
    if command -v espeak >/dev/null 2>&1; then
        ( espeak -v pt-br -s 150 -p 40 "$_txt" 2>/dev/null ) &
        return 0
    fi
    if command -v spd-say >/dev/null 2>&1; then
        ( spd-say -l pt-BR "$_txt" 2>/dev/null ) &
        return 0
    fi
    return 0
}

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
# Formata a data para exibição em português: 2026-12-05 [09:00] -> 05 do 12 de 2026 [09:00]
data_br_quando() {
    local d="${1:-}" h="${2:-}" y m dd
    if [[ "$d" =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})$ ]]; then
        y="${BASH_REMATCH[1]}"; m="${BASH_REMATCH[2]}"; dd="${BASH_REMATCH[3]}"
        if [ -n "$h" ]; then
            printf '%s do %s de %s %s' "$dd" "$m" "$y" "$h"
        else
            printf '%s do %s de %s' "$dd" "$m" "$y"
        fi
    else
        [ -n "$h" ] && printf '%s %s' "$d" "$h" || printf '%s' "$d"
    fi
}

carregar() {
    local agora="$(date +%s)" linha marcado quando sit row txt n=0
    : > "$TMPDIR_A/pass"; : > "$TMPDIR_A/fut"
    while IFS= read -r linha || [ -n "$linha" ]; do
        [ -z "${linha//[[:space:]]/}" ] && continue
        n=$((n + 1)); P_N="$n"
        parse_linha "$linha"
        marcado=0
        grep -qxF "$P_CHAVE" "$FEITOS" 2>/dev/null && marcado=1
        # Passado continua PENDENTE por até LEMBRETE_MAX_HORAS (48h): o vigia
        # insiste nesse tempo e a tela mostra ☐ ATRASADO, para não acontecer
        # de o compromisso virar "ticado" sozinho e ninguém mais avisar.
        if [ "$P_TS" -lt "$agora" ] && \
           [ $((agora - P_TS)) -gt $(( ${LEMBRETE_MAX_HORAS:-48} * 3600 )) ]; then
            marcado=1
        fi
        # desmarcado à mão vence a data (item passado volta a "não feito")
        grep -qxF "$P_CHAVE" "$ABERTOS" 2>/dev/null && marcado=0
        if [ "$P_TS" -lt "$agora" ]; then
            sit="JA PASSOU"
        else
            sit="AGENDADO"
        fi
        quando="$(data_br_quando "$P_DATA" "$P_HORA")"
        # Dois blocos por ESTADO, não por data: TICADO = resolvido; o resto
        # fica em AGENDADOS (os atrasados ali, marcados com [ATRASADO]).
        if [ "$marcado" = 1 ]; then
            row="$P_N|☑|$quando|TICADO|$P_TXT"
            printf '%s\t%s\n' "$P_TS" "$row" >> "$TMPDIR_A/pass"
        else
            if [ "$P_TS" -lt "$agora" ]; then
                sit="ATRASADO"
                txt="$P_TXT   [ATRASADO]"
            else
                txt="$P_TXT"
            fi
            row="$P_N|☐|$quando|$sit|$txt"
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
        "$(date '+%d/%m/%Y %H:%M:%S')   •   Dados em: $AGENDA_DIR"

    kdu_rel_secao "$out" "TICADOS — marcados como feitos" \
        "$n_pass" "QUANDO" "COMPROMISSO"
    if [ "$n_pass" -gt 0 ]; then
        while IFS=$'\t' read -r ts row; do
            IFS='|' read -r id marca quando sit txt <<< "$row"
            kdu_rel_cor_proximo
            kdu_rel_linha "$out" "$marca" "$quando" "$txt" "$KDU9_REL_COR_ATUAL"
        done < <(sort -n "$TMPDIR_A/pass")
    else
        kdu_rel_vazio "$out" "(nenhum compromisso ticado)"
    fi

    kdu_rel_secao "$out" "AGENDADOS — ainda não resolvidos (atrasados no topo)" \
        "$n_fut" "QUANDO" "COMPROMISSO"
    if [ "$n_fut" -gt 0 ]; then
        while IFS=$'\t' read -r ts row; do
            IFS='|' read -r id marca quando sit txt <<< "$row"
            kdu_rel_cor_proximo
            kdu_rel_linha "$out" "$marca" "$quando" "$txt" "$KDU9_REL_COR_ATUAL"
        done < <(sort -n "$TMPDIR_A/fut")
    else
        kdu_rel_vazio "$out" "(nenhum compromisso agendado)"
    fi

    kdu_rel_rodape "$out" "$n_pass ticado(s) e $n_fut pendente(s)." \
        "ONDE OS COMPROMISSOS FICAM" \
        "  $AGENDA_DIR" \
        "  ($AGENDA_MODO)" \
        "Agenda     : $AGENDA" \
        "Concluídos : $FEITOS" \
        "Lembretes  : $(lembretes_resumo)" \
        "Botões: novo / editar / marcar / desmarcar / excluir / ouvir / apresentação / backups."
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
selecao_linhas() { # $1 = feito | abrir | excluir | editar
    local modo="$1" grupo titulo id marca quando sit txt achou cor
    KDU9_REL_COR_SEQ=0
    for grupo in "$TMPDIR_A/pass" "$TMPDIR_A/fut"; do
        [ -s "$grupo" ] || continue
        case "$grupo" in
            */pass) titulo="TICADOS — marcados como feitos" ;;
            *)      titulo="AGENDADOS — ainda não resolvidos (inclui atrasados)" ;;
        esac
        achou=0
        while IFS='|' read -r id marca quando sit txt; do
            # Avança a cor para TODO registro na mesma ordem da tela principal,
            # mesmo os filtrados, para manter a mesma cor do compromisso.
            kdu_rel_cor_proximo
            cor="$KDU9_REL_COR_ATUAL"
            case "$modo" in
                feito)  # só o que aparece DESMARCADO na tela
                    [ "$marca" = "☐" ] || continue ;;
                abrir)  # tudo o que aparece TICADO, inclusive os já passados
                    [ "$marca" = "☑" ] || continue ;;
                # editar/excluir mostram tudo (a escolha é do dono)
            esac
            if [ "$achou" -eq 0 ]; then
                printf 'FALSE\n\n  ▓▓ %s\n#555555\n' "$titulo"
            fi
            achou=1
            printf 'FALSE\n%s\n  %-*s %-*s %s\n%s\n' \
                "$id" "$KDU9_REL_W1" "$marca" "$KDU9_REL_W2" "$quando" "$txt" "$cor"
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
  (o script fica em $SELF_DIR)

OS DOIS BLOCOS DA TELA
  ☑ TICADOS    — marcados como feitos.
  ☐ AGENDADOS  — ainda não resolvidos; os atrasados vêm primeiro,
                 com a marca [ATRASADO]. O lembrete insiste neles
                 até você marcar como feito, desmarcar ou excluir.

O QUE VOCÊ PODE FAZER
  1. Novo agendamento — data, hora opcional e descrição;
  2. Editar agendamento — escolhe UM compromisso e o formulário volta
               preenchido: corrija data, hora ou texto. Serve para
               consertar o que foi digitado errado (não precisa
               excluir e criar de novo);
  3. Marcar como feito — abre a lista no mesmo estilo desta tela, com
               caixa de marcação: marque um ou vários e confirme;
  4. Desmarcar — mesma lista, mostrando só os ticados, para devolver
               um ou vários para "agendado";
  5. Excluir — abre a lista de compromissos no mesmo estilo desta
               tela, com uma caixa de marcação em cada linha: marque
               os que quer tirar, clique em Excluir e confirme;
  6. Ouvir agenda — lê o resumo em voz alta;
  7. Backups — guarda uma cópia dos dados antes de cada mudança e
               permite restaurar uma cópia antiga.

ONDE OS COMPROMISSOS FICAM (nesta tela, agora)
  $AGENDA_DIR
  ($AGENDA_MODO)

  Agenda     : $AGENDA
  Concluídos : $FEITOS
  Reabertos  : $ABERTOS
  Backups    : $BACKUPS_DIR

  Se a pasta do programa não puder ser gravada (caso da ISO, onde o
  /opt é somente leitura), a agenda passa sozinha para a pasta da sua
  conta e é ela que aparece acima — nunca dá erro de permissão.

AVISO REPETIDO (até resolver)
  Quando chega o horário, um vigia avisa em voz alta e na tela. Se o
  compromisso não for marcado como feito, desmarcado ou excluído, ele
  avisa de novo:
    • a cada ${LEMBRETE_INTERVALO:-600} segundos na primeira hora
      (hoje: $(( ${LEMBRETE_INTERVALO:-600} / 60 )) minutos);
    • depois, a cada $(( ${LEMBRETE_INTERVALO_LONGO:-1800} / 60 )) minutos;
    • sem falar entre ${LEMBRETE_SILENCIO_INI:-22}h e ${LEMBRETE_SILENCIO_FIM:-7}h;
    • para depois de ${LEMBRETE_MAX_HORAS:-48}h sem resolução.
  Situação agora: $(lembretes_resumo).
  O botão "Lembretes" liga/desliga e muda o ritmo.
TXT
    while :; do
        yad --text-info --title="KDu9 Agendar — Apresentação" \
            --window-icon="appointment-new" --center --width=680 --height=560 \
            --filename="$TMPDIR_A/apresentacao.txt" \
            --fore=#e6e6e6 --back=#1a1a2e \
            --button="Entrar na agenda:0" --button="Ouvir apresentação:2" \
            --button="Fechar:1" 2>/dev/null
        rc=$?
        if [ "$rc" = 2 ]; then
            fala "Este é o KDu9 Agendar. Ele mostra os compromissos ticados, que já passaram, e os agendados. Você pode criar, editar, marcar, desmarcar, excluir e ouvir a agenda."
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
# EDITAR — mesma lista das outras ações, mas escolhe UM compromisso e o
# formulário volta preenchido com data, hora e texto atuais. Nasceu de um
# caso real: escrever errado na recepção e ter de corrigir à mão no arquivo.
# Salvar substitui a linha antiga (guarda backup antes) e leva junto o
# estado "feito/desmarcado" para a chave nova.
# ---------------------------------------------------------------------------
editar_agendamento() {
    local linhas="$TMPDIR_A/editar-linhas.txt" conf="$TMPDIR_A/editar-conf.txt"
    local cabeca form out rc linha id n=0 alvo=0 quando
    local antigo_data="" antigo_hora="" antigo_txt="" antigo_chave=""
    local data="" hora="" txt="" novo="" tmpf tmpa
    local -a sel=()

    selecao_linhas editar > "$linhas"
    if [ ! -s "$linhas" ]; then
        fala "A agenda está vazia. Crie um agendamento primeiro."
        return 0
    fi

    cabeca="$KDU9_REL_LINHA
  KDu9 • Agendar — Editar agendamento
  $(date '+%d/%m/%Y %H:%M:%S')   •   $AGENDA_DIR
$KDU9_REL_LINHA
  Marque UM compromisso e clique em Editar. O formulário abre com a
  data, a hora e o texto atuais — corrija o que estiver errado."

    out="$(bash "$KDU9_REL_ROOT/kdu9-relatorio.sh" --select "$linhas" --title "KDu9 • Agendar — Editar agendamento" --width "${KDU9_REL_LARGURA_PX:-980}" --height 620 --text "$cabeca" --ok-label "Editar" 2>/dev/null)"
    rc=$?
    [ "$rc" -eq 0 ] || return 0

    while IFS= read -r linha || [ -n "$linha" ]; do
        id="$(printf '%s' "$linha" | cut -d'|' -f1 | tr -cd '0-9')"
        [ -n "$id" ] && sel+=("$id")
    done <<< "$out"

    if [ "${#sel[@]}" -eq 0 ]; then
        fala "Nenhum compromisso foi escolhido."
        return 0
    fi
    if [ "${#sel[@]}" -gt 1 ]; then
        yad --info --title="KDu9 Agendar" --center \
            --text="Edite um de cada vez: escolha só um compromisso." 2>/dev/null
        fala "Escolha só um compromisso para editar."
        return 0
    fi
    alvo="${sel[0]}"

    # lê a linha atual (mesma numeração de linhas usada em todo o script)
    while IFS= read -r linha || [ -n "$linha" ]; do
        [ -z "${linha//[[:space:]]/}" ] && continue
        n=$((n + 1))
        [ "$n" -eq "$alvo" ] || continue
        parse_linha "$linha"
        antigo_data="$P_DATA"; antigo_hora="$P_HORA"
        antigo_txt="$P_TXT"; antigo_chave="$P_CHAVE"
        break
    done < "$AGENDA"
    [ -n "$antigo_chave" ] || { fala "Não encontrei esse compromisso."; return 0; }

    form="$(yad --form --title="KDu9 — Editar agendamento" --center --width=540 \
        --text="Altere o que estiver errado e clique em Salvar.\nData no formato AAAA-MM-DD; hora HH:MM (pode ficar vazia)." \
        --field="Data (AAAA-MM-DD):" "$antigo_data" \
        --field="Hora (HH:MM, pode deixar vazio):" "$antigo_hora" \
        --field="Compromisso:" "$antigo_txt" \
        --button="Salvar:0" --button="Cancelar:1" 2>/dev/null)" || return 0
    data="$(trim "$(printf '%s' "$form" | cut -d'|' -f1)")"
    hora="$(trim "$(printf '%s' "$form" | cut -d'|' -f2)")"
    txt="$(trim "$(printf '%s' "$form" | cut -d'|' -f3-)")"
    txt="${txt%|}"          # yad termina a linha com o separador
    txt="$(trim "$txt")"
    txt="${txt//|//}"
    [ -n "$data" ] && [ -n "$txt" ] || { fala "Nada foi alterado."; return 0; }
    if ! date -d "$data" +%Y-%m-%d >/dev/null 2>&1; then
        yad --error --title="KDu9 Agendar" --text="Data inválida: $data" 2>/dev/null
        fala "Data inválida."
        return 0
    fi
    if [ -n "$hora" ] && ! date -d "$data $hora" +%H:%M >/dev/null 2>&1; then
        yad --error --title="KDu9 Agendar" --text="Hora inválida: $hora" 2>/dev/null
        fala "Hora inválida."
        return 0
    fi
    data="$(date -d "$data" +%Y-%m-%d)"
    if [ -n "$hora" ]; then
        hora="$(date -d "$data $hora" +%H:%M)"
        novo="$data $hora $txt"
    else
        novo="$data $txt"
    fi

    # Prévia no padrão do relatório: como estava x como vai ficar
    kdu_rel_cabecalho "$conf" "KDu9 • Agendar — Confirmar edição" \
        "$(date '+%d/%m/%Y %H:%M:%S')   •   $AGENDA_DIR"
    kdu_rel_secao "$conf" "COMO ESTAVA" "1" "QUANDO" "COMPROMISSO"
    quando="$(data_br_quando "$antigo_data" "$antigo_hora")"
    kdu_rel_cor_proximo
    kdu_rel_linha "$conf" "•" "$quando" "$antigo_txt" "$KDU9_REL_COR_ATUAL"
    kdu_rel_secao "$conf" "COMO VAI FICAR" "1" "QUANDO" "COMPROMISSO"
    quando="$(data_br_quando "$data" "$hora")"
    kdu_rel_linha "$conf" "•" "$quando" "$txt" "$KDU9_REL_COR_ATUAL"
    kdu_rel_rodape "$conf" "1 compromisso alterado." \
        "Onde ele fica: $AGENDA_DIR" \
        "A agenda atual é guardada em Backups antes de salvar."
    kdu_rel_mostrar "$conf" "KDu9 • Agendar — Confirmar edição" \
        --button="Salvar!gtk-ok:0" --button="Cancelar!gtk-cancel:1" || return 0

    snapshot_agenda
    printf '%s\n' "$novo" > "$TMPDIR_A/editar-nova.txt"
    awk -v n="$alvo" '
        FNR == NR { nova = $0; next }
        /^[[:space:]]*$/ { print; next }
        { c++; print (c == n ? nova : $0) }
    ' "$TMPDIR_A/editar-nova.txt" "$AGENDA" > "$TMPDIR_A/agenda.editada" \
        || { fala "Não consegui preparar a edição."; return 0; }
    if ! mv -f "$TMPDIR_A/agenda.editada" "$AGENDA" 2>/dev/null; then
        fala "Não consegui salvar a agenda."
        return 0
    fi

    # a chave mudou (é data+hora+texto): leva o estado junto
    if [ "$antigo_chave" != "$novo" ]; then
        local agora_ts novo_ts era_feito=0 era_aberto=0
        agora_ts="$(date +%s)"
        if [ -n "$hora" ]; then
            novo_ts="$(date -d "$data $hora" +%s 2>/dev/null || echo 0)"
        else
            novo_ts="$(date -d "$data 23:59" +%s 2>/dev/null || echo 0)"
        fi
        grep -qxF "$antigo_chave" "$FEITOS"  2>/dev/null && era_feito=1
        grep -qxF "$antigo_chave" "$ABERTOS" 2>/dev/null && era_aberto=1
        tmpf="$TMPDIR_A/feitos.edit"; tmpa="$TMPDIR_A/abertos.edit"

        # tira a chave antiga dos dois arquivos (sem deixar rastro)
        if [ -s "$FEITOS" ]; then
            grep -vxF "$antigo_chave" "$FEITOS" > "$tmpf" 2>/dev/null || : > "$tmpf"
        else
            : > "$tmpf"
        fi
        if [ -s "$ABERTOS" ]; then
            grep -vxF "$antigo_chave" "$ABERTOS" > "$tmpa" 2>/dev/null || : > "$tmpa"
        else
            : > "$tmpa"
        fi

        # "desmarcado à mão" continua desmarcado; "feito" só continua feito
        # se a nova data ainda for passada (remarcar para o futuro = agendado)
        if [ "$era_aberto" = 1 ]; then
            printf '%s\n' "$novo" >> "$tmpa"
        elif [ "$era_feito" = 1 ] && [ "$novo_ts" -lt "$agora_ts" ]; then
            printf '%s\n' "$novo" >> "$tmpf"
        fi
        mv -f "$tmpf" "$FEITOS" 2>/dev/null || true
        mv -f "$tmpa" "$ABERTOS" 2>/dev/null || true
    fi
    fala "Compromisso editado: $txt, para $data $hora."
}

# ---------------------------------------------------------------------------
# LEMBRETES — liga o vigia e deixa o dono escolher o ritmo.
# O vigia fica em segundo plano (1 instância só) e repete o aviso até o
# compromisso ser marcado como feito, desmarcado ou excluído.
# ---------------------------------------------------------------------------
lembrete_iniciar() {
    [ -f "$LEMBRETE_SH" ] || return 0
    [ "${LEMBRETE_ATIVO:-1}" = "1" ] || return 0
    # já existe? o próprio vigia detecta a instância e sai; nunca duplica
    if command -v setsid >/dev/null 2>&1; then
        setsid bash "$LEMBRETE_SH" >/dev/null 2>&1 &
    else
        nohup bash "$LEMBRETE_SH" >/dev/null 2>&1 &
    fi
}

lembretes_resumo() {
    if [ "${LEMBRETE_ATIVO:-1}" = "1" ]; then
        printf 'ligados: a cada %s min (depois da 1a hora, %s min)' \
            "$(( ${LEMBRETE_INTERVALO:-600} / 60 ))" \
            "$(( ${LEMBRETE_INTERVALO_LONGO:-1800} / 60 ))"
    else
        printf 'desligados'
    fi
}

lembretes_dialogo() {
    local out rc chk=TRUE ativo inter longo confdir
    ativo="${LEMBRETE_ATIVO:-1}"
    [ "$ativo" = "1" ] && chk=TRUE || chk=FALSE
    inter=$(( ${LEMBRETE_INTERVALO:-600} / 60 ))
    longo=$(( ${LEMBRETE_INTERVALO_LONGO:-1800} / 60 ))
    [ "$inter" -ge 1 ] || inter=10
    [ "$longo" -ge 1 ] || longo=30

    out="$(yad --form --title="KDu9 Agendar — Lembretes" --center --width=620 \
        --text="O vigia avisa em voz alta quando chega o horário e <b>insiste</b> até você marcar como feito, desmarcar ou excluir.\n\nHorário de silêncio: ${LEMBRETE_SILENCIO_INI}h às ${LEMBRETE_SILENCIO_FIM}h.\nPara depois de ${LEMBRETE_MAX_HORAS}h sem resolução.\n\nOnde ele procura: $AGENDA_DIR" \
        --field="Avisar quando chegar o horário:CHK" "$chk" \
        --field="Repetir a cada (minutos, na 1a hora):NUM" "$inter" \
        --field="Depois da 1a hora, a cada (minutos):NUM" "$longo" \
        --button="Salvar:0" --button="Cancelar:1" 2>/dev/null)" || return 0
    rc=$?
    [ "$rc" -eq 0 ] || return 0

    ativo="$(printf '%s' "$out" | cut -d'|' -f1)"
    inter="$(printf '%s' "$out" | cut -d'|' -f2 | tr -cd '0-9')"
    longo="$(printf '%s' "$out" | cut -d'|' -f3 | tr -cd '0-9')"
    [ "$ativo" = "TRUE" ] && ativo=1 || ativo=0
    [ -n "$inter" ] && [ "$inter" -ge 1 ] && [ "$inter" -le 720 ] || inter=10
    [ -n "$longo" ] && [ "$longo" -ge 1 ] && [ "$longo" -le 720 ] || longo=30

    confdir="$(dirname "$LEMBRETE_CONF")"
    mkdir -p "$confdir" 2>/dev/null || true
    chmod 700 "$confdir" 2>/dev/null || true
    ( umask 077
      cat > "$LEMBRETE_CONF" <<CONF
# KDu9 Agendar — lembretes (escrito pela tela Lembretes)
LEMBRETE_ATIVO=$ativo
LEMBRETE_INTERVALO=$(( inter * 60 ))
LEMBRETE_INTERVALO_LONGO=$(( longo * 60 ))
LEMBRETE_SILENCIO_INI=${LEMBRETE_SILENCIO_INI:-22}
LEMBRETE_SILENCIO_FIM=${LEMBRETE_SILENCIO_FIM:-7}
LEMBRETE_MAX_HORAS=${LEMBRETE_MAX_HORAS:-48}
CONF
    ) 2>/dev/null || true

    LEMBRETE_ATIVO="$ativo"
    LEMBRETE_INTERVALO=$(( inter * 60 ))
    LEMBRETE_INTERVALO_LONGO=$(( longo * 60 ))
    bash "$LEMBRETE_SH" --parar >/dev/null 2>&1 || true
    if [ "$ativo" = "1" ]; then
        lembrete_iniciar
        fala "Lembretes ligados: aviso a cada $inter minutos."
    else
        fala "Lembretes desligados."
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
                hora="${hora:0:2}:${hora:2:2}:${hora:4:2} ${hora:7}" ;;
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
    local out rc base rotulo conteudo dia hora n_a presente quando cabeca d h t texto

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
  guardada em Backups antes de ser substituída.
  Os compromissos de cada cópia aparecem logo abaixo dela — use
  a busca (lupa) para achar um pelo nome e selecione a linha."

    # monta 3 campos por linha: rótulo / conteúdo / base (coluna escondida).
    # Além do cabeçalho da cópia, cada compromisso vira uma linha (indentada),
    # com a MESMA base na coluna escondida: assim a pessoa acha o compromisso
    # que quer na PRIMEIRA tela e clica direto nele para restaurar a cópia.
    : > "$TMPDIR_A/backups-yad.txt"
    while IFS=$'\t' read -r base rotulo conteudo; do
        printf '%s\n%s\n%s\n' "📦 $rotulo" "$conteudo" "$base" \
            >> "$TMPDIR_A/backups-yad.txt"
        while IFS= read -r presente; do
            # rtrim + pipes/tabs como no limpar_txt, mas sem criar processo por item
            presente="${presente%"${presente##*[![:space:]]}"}"
            [ -z "${presente//[[:space:]]/}" ] && continue
            presente="${presente//|//}"; presente="${presente//$'\t'/ }"
            read -r d h t <<< "$presente"
            if [[ "$h" =~ ^[0-9][0-9]:[0-9][0-9]$ ]]; then
                quando="$d $h"; texto="$t"
            else
                quando="$d"; texto="$h $t"
            fi
            printf '%s\n%s\n%s\n' "      • $quando" "$texto" "$base" \
                >> "$TMPDIR_A/backups-yad.txt"
        done < <(ler_bk_um "$base" agenda.txt)
    done < "$lista"

    out="$(yad --list --title="KDu9 • Agendar — Restaurar backup" \
        --window-icon="${KDU9_REL_ICON:-appointment-new}" --center \
        --width="${KDU9_REL_LARGURA_PX:-900}" --height=560 \
        --fontname="${KDU9_REL_FONTE:-Monospace 10}" \
        --text="$cabeca" \
        --column="QUANDO / CÓPIA" --column="COMPROMISSO" --column="Caminho" \
        --hide-column=3 --print-column=3 --expand-column=2 \
        --search-column=2 --wrap-cols=2 \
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
            quando="$(data_br_quando "$P_DATA" "$P_HORA")"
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
    txt="${txt%|}"          # yad termina a linha com o separador
    txt="$(trim "$txt")"
    txt="${txt//|//}"
    [ -n "$data" ] && [ -n "$txt" ] || return 0
    if ! date -d "$data" +%Y-%m-%d >/dev/null 2>&1; then
        yad --error --title="KDu9 Agendar" --text="Data inválida: $data" 2>/dev/null
        fala "Data inválida."
        return 0
    fi
    if [ -n "$hora" ] && ! date -d "$data $hora" +%H:%M >/dev/null 2>&1; then
        yad --error --title="KDu9 Agendar" --text="Hora inválida: $hora" 2>/dev/null
        fala "Hora inválida."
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
    local n_pass n_fut prox
    n_pass="$(wc -l < "$TMPDIR_A/pass")"
    n_fut="$(wc -l < "$TMPDIR_A/fut")"
    # Próximo em aberto. Tira o marcador [ATRASADO] da tela — ele é só
    # visual e o Piper leria "colchete atrasado colchete".
    prox=""
    [ -s "$TMPDIR_A/fut" ] && prox="$(sort -n "$TMPDIR_A/fut" | head -1 \
        | cut -d'|' -f3,5 | tr '|' ' ' | sed 's/[[:space:]]*\[ATRASADO\]//g; s/[[:space:]]*[.;,]\+$//')"
    # Frase natural: NUNCA fala "0 compromissos" (soava como erro para quem
    # ouve) e acerta singular/plural. Cada caso é um `fala "..."` direto,
    # de propósito: o Corretor de Falas lê estas linhas para exibir/editar.
    if [ "$n_pass" -eq 0 ] && [ "$n_fut" -eq 0 ]; then
        fala "Você não tem compromissos ticados nem pendentes."
    elif [ "$n_pass" -eq 0 ]; then
        if [ "$n_fut" -eq 1 ]; then
            fala "Você tem 1 compromisso pendente, incluindo os atrasados."
        else
            fala "Você tem $n_fut compromissos pendentes, incluindo os atrasados."
        fi
    elif [ "$n_fut" -eq 0 ]; then
        if [ "$n_pass" -eq 1 ]; then
            fala "Você tem 1 compromisso ticado e nenhum pendente."
        else
            fala "Você tem $n_pass compromissos ticados e nenhum pendente."
        fi
    elif [ "$n_pass" -eq 1 ] && [ "$n_fut" -eq 1 ]; then
        fala "Você tem 1 compromisso ticado e 1 pendente, incluindo os atrasados."
    elif [ "$n_pass" -eq 1 ]; then
        fala "Você tem 1 compromisso ticado e $n_fut pendentes, incluindo os atrasados."
    elif [ "$n_fut" -eq 1 ]; then
        fala "Você tem $n_pass compromissos ticados e 1 pendente, incluindo os atrasados."
    else
        fala "Você tem $n_pass compromissos ticados e $n_fut pendentes, incluindo os atrasados."
    fi
    [ -n "$prox" ] && fala "O próximo é: $prox."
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

    out="$(bash "$KDU9_REL_ROOT/kdu9-relatorio.sh" --select "$linhas" --title "KDu9 • Agendar — $titulo" --width "${KDU9_REL_LARGURA_PX:-980}" --height 620 --text "$cabeca" --ok-label "$titulo" 2>/dev/null)"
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
                *" $id "*)
                    kdu_rel_cor_proximo
                    kdu_rel_linha "$conf" "☑" "$quando" "$txt" "$KDU9_REL_COR_ATUAL"
                    ;;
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

# o vigia dos lembretes sobe junto com a agenda (1 instância só)
lembrete_iniciar

# "--relatorio" abre direto no relatório (útil para ver a lista sem a apresentação)
[ "${1:-}" = "--relatorio" ] || apresentar || exit 0

while :; do
    carregar
    relatorio_text "$TMPDIR_A/relatorio.txt"
    kdu_rel_mostrar "$TMPDIR_A/relatorio.txt" \
        "KDu9 • Agendar — Relatório de compromissos" \
        --width=900 \
        --button="Novo:2" --button="Editar:9" \
        --button="Feito:3" \
        --button="Desmarcar:4" --button="Exclui:5" \
        --button="Ouvir:6" --button="Apresentar:7" \
        --button="Backup:8" --button="Lembrar:10" --button="Fechar!gtk-close:1"
    rc=$?
    case "$rc" in
        2) novo_agendamento ;;
        3) selecionar_varios feito ;;
        4) selecionar_varios abrir ;;
        5) selecionar_varios excluir ;;
        6) ouvir_agenda ;;
        7) apresentar || break ;;
        8) restaurar_backup ;;
        9) editar_agendamento ;;
        10) lembretes_dialogo ;;
        *) break ;;
    esac
done
exit 0
