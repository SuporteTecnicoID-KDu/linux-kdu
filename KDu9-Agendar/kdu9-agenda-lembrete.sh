#!/usr/bin/env bash
# ==========================================================================
# Projeto          : Linux KDu9 (Index Data)
# Script           : kdu9-agenda-lembrete.sh — vigia dos compromissos
# ---------------------------------------------------------------------------
# Módulo de voz: carrega as funções kdu_falar, kdu_quando_falado e kdu_data_falada
# ---------------------------------------------------------------------------
source /opt/Scripts/Progs/KDu9-Sw-Center/KDu9-Voz/kdu-falar.sh 2>/dev/null || true
# Criado em        : 03/12/2026 (pedido do dono)
# --------------------------------------------------------------------------
# POR QUE EXISTE
#   Um aviso só não resolve: às vezes a pessoa não ouve e o compromisso
#   passa. Este vigia fica rodando em segundo plano e, quando o horário
#   de um compromisso chega, AVISA DE NOVO de tempos em tempos — em voz
#   alta e com notificação na tela — até que o compromisso seja:
#     • marcado como feito   -> entra em kdu9-agenda-concluidos.txt
#     • excluído             -> sai do kdu9-agenda.txt
#   Enquanto estiver pendente (inclusive "desmarcado"), ele insiste.
#
# RITMO PADRÃO (ajustável em ~/.config/kdu9/agenda-lembrete.conf)
#   • avisa assim que o horário chega;
#   • repete a cada 10 minutos na primeira hora;
#   • depois, a cada 30 minutos;
#   • para depois de 48h (evita ficar cobrando coisa velha);
#   • fica calado entre 22h e 7h (volta a avisar às 7h).
#
# USO
#   bash kdu9-agenda-lembrete.sh          # fica vigiando (1 instância só)
#   bash kdu9-agenda-lembrete.sh --uma-vez  # uma passada (para teste)
#   bash kdu9-agenda-lembrete.sh --parar    # encerra o vigia em execução
#
# A agenda abre o vigia sozinha; o login também (atalho de autostart).
# Nada aqui altera a agenda: o vigia só LÊ e avisa.
# ==========================================================================
set -u

SELF_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

# ---------------------------------------------------------------- dados -----
# Mesma regra da agenda: pasta do programa se gravável; senão, a do usuário.
AGENDA_DIR="${KDU9_AGENDA_DIR:-$SELF_DIR/Agendamentos}"
if ! mkdir -p "$AGENDA_DIR" 2>/dev/null || [ ! -w "$AGENDA_DIR" ]; then
    AGENDA_DIR="$HOME/.local/share/kdu9/Agenda/Agendamentos"
    mkdir -p "$AGENDA_DIR" 2>/dev/null || true
fi
AGENDA="${KDU9_AGENDA:-$AGENDA_DIR/kdu9-agenda.txt}"
FEITOS="${KDU9_AGENDA_FEITOS:-$AGENDA_DIR/kdu9-agenda-concluidos.txt}"
ABERTOS="${KDU9_AGENDA_ABERTOS:-$AGENDA_DIR/kdu9-agenda-reabertos.txt}"

CONF="${KDU9_LEMBRETE_CONF:-$HOME/.config/kdu9/agenda-lembrete.conf}"
ESTADO="$AGENDA_DIR/.lembrete-estado"
LOG="$AGENDA_DIR/.lembrete.log"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/kdu9-agenda-lembrete.lock"

# ---------------------------------------------------------------- padrões ---
LEMBRETE_ATIVO=1
LEMBRETE_INTERVALO=600        # 10 min (primeira hora)
LEMBRETE_INTERVALO_LONGO=1800 # 30 min (depois da primeira hora)
LEMBRETE_SILENCIO_INI=22
LEMBRETE_SILENCIO_FIM=7
LEMBRETE_MAX_HORAS=48
LEMBRETE_DIA_INTEIRO=8        # compromisso sem hora: avisa a partir das 8h
# config do usuário (mesmos nomes de variável)
[ -r "$CONF" ] && . "$CONF" 2>/dev/null || true

# ---------------------------------------------------------------- voz -------
KDU_FALAR=""
for _voz in \
    "$SELF_DIR/../KDu9-Voz/kdu-falar.sh" \
    "/opt/Scripts/Progs/KDu9-Sw-Center/KDu9-Voz/kdu-falar.sh" \
    "$HOME/.local/share/kdu9/KDu9-Voz/kdu-falar.sh" \
    "$SELF_DIR/KDu9-Voz/kdu-falar.sh"; do
    if [ -f "$_voz" ]; then KDU_FALAR="$_voz"; break; fi
done
[ -n "$KDU_FALAR" ] && . "$KDU_FALAR" 2>/dev/null || true
# Fala com fallback portátil: usa a voz oficial (Cadu/Piper) quando existe;
# se o Cadu não estiver instalado, cai no espeak-ng / espeak / spd-say nativo.
fala() {
    local _txt="${1:-}"
    [ -n "$_txt" ] || return 0
    # data/hora com pausas também no fallback (ver kdu_quando_falado)
    if declare -F kdu_quando_falado >/dev/null 2>&1; then
        _txt="$(kdu_quando_falado "$_txt")"
    elif declare -F kdu_data_falada >/dev/null 2>&1; then
        _txt="$(kdu_data_falada "$_txt")"
    fi
    if command -v kdu_falar >/dev/null 2>&1 && kdu_falar "$_txt" 2>/dev/null; then
        return 0
    fi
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

# ---------------------------------------------------------------- utilidades -
log() { [ -w "$AGENDA_DIR" ] || return 0
        printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG" 2>/dev/null || true; }

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }
limpar_txt() { printf '%s' "$1" | sed 's/[[:space:]]*|$//; s/|/\//g; s/\t/ /g'; }

pid_vivo() { [ -f "$1" ] && kill -0 "$(cat "$1" 2>/dev/null)" 2>/dev/null; }

parar() {
    local pidf="${LOCK}.pid"
    if pid_vivo "$pidf"; then
        kill "$(cat "$pidf")" 2>/dev/null || true
        sleep 1
        pid_vivo "$pidf" && kill -9 "$(cat "$pidf")" 2>/dev/null || true
        rm -f "$pidf"
    fi
    rm -rf "$LOCK" 2>/dev/null || true
}

# ---------------------------------------------------------------- vigia ------
# Uma passada: avisa o que já chegou e ainda não foi resolvido.
verificar() {
    local agora hora_atual d h tts ts chave txt quando_txt idx pendentes=0 linha
    local -a devidos=() chaves=() datas=() horas=() textos=()
    agora="$(date +%s)"
    hora_atual="$(date +%H)"; hora_atual=$((10#$hora_atual))

    # horário de silêncio: não fala nem notifica (continua vivo)
    if [ "$LEMBRETE_SILENCIO_INI" -gt "$LEMBRETE_SILENCIO_FIM" ]; then
        if [ "$hora_atual" -ge "$LEMBRETE_SILENCIO_INI" ] || \
           [ "$hora_atual" -lt "$LEMBRETE_SILENCIO_FIM" ]; then
            return 0
        fi
    else
        if [ "$hora_atual" -ge "$LEMBRETE_SILENCIO_INI" ] && \
           [ "$hora_atual" -lt "$LEMBRETE_SILENCIO_FIM" ]; then
            return 0
        fi
    fi

    [ -f "$AGENDA" ] || return 0

    while IFS= read -r _linha || [ -n "$_linha" ]; do
        [ -z "${_linha//[[:space:]]/}" ] && continue
        linha="$(limpar_txt "$_linha")"
        read -r d h tts <<< "$linha"
        if [[ "$h" =~ ^[0-9][0-9]:[0-9][0-9]$ ]]; then
            ts="$(date -d "$d $h" +%s 2>/dev/null || echo 0)"
        else
            tts="$(trim "$h $tts")"; h=""
            ts="$(date -d "$(printf '%s %02d:00' "$d" "$LEMBRETE_DIA_INTEIRO")" +%s 2>/dev/null || echo 0)"
        fi
        [ "$ts" -gt 0 ] || continue
        [ "$ts" -le "$agora" ] || continue                     # ainda não chegou
        [ $((agora - ts)) -le $((LEMBRETE_MAX_HORAS * 3600)) ] || continue
        # já foi marcado como feito? então não cobra mais
        if [ -f "$FEITOS" ] && grep -qxF "$linha" "$FEITOS" 2>/dev/null; then
            continue
        fi
        devidos+=("$ts"); chaves+=("$linha"); datas+=("$d")
        horas+=("$h"); textos+=("$tts")
    done < "$AGENDA"

    [ "${#chaves[@]}" -gt 0 ] || return 0

    # estado: última vez que cada compromisso foi avisado
    [ -f "$ESTADO" ] && cp -f "$ESTADO" "$ESTADO.novo" 2>/dev/null || : > "$ESTADO.novo"
    chmod 600 "$ESTADO.novo" 2>/dev/null || true

    for idx in "${!chaves[@]}"; do
        chave="${chaves[$idx]}"; ts="${devidos[$idx]}"
        txt="${textos[$idx]}"; d="${datas[$idx]}"; h="${horas[$idx]}"
        local ultimo=0 intervalo elapsed dia_frase hora_frase frase
        ultimo="$(awk -F'\t' -v k="$chave" '$1 == k { print $2; exit }' "$ESTADO.novo" 2>/dev/null)"
        [ -n "$ultimo" ] || ultimo=0
        elapsed=$(( agora - ts ))
        if [ "$elapsed" -lt 3600 ]; then
            intervalo="${LEMBRETE_INTERVALO:-600}"
        else
            intervalo="${LEMBRETE_INTERVALO_LONGO:-1800}"
        fi
        [ "$intervalo" -ge 60 ] || intervalo=60
        [ $((agora - ultimo)) -ge "$intervalo" ] || continue

        if [ "$d" = "$(date +%Y-%m-%d)" ]; then
            dia_frase="hoje"
        elif [ "$(date -d "$d" +%Y 2>/dev/null)" = "$(date +%Y)" ]; then
            dia_frase="dia $(date -d "$d" '+%d/%m' 2>/dev/null)"
        else
            dia_frase="dia $(date -d "$d" '+%d/%m/%Y' 2>/dev/null)"
        fi
        if [ -n "$h" ]; then hora_frase=", às $h"; else hora_frase=""; fi
        frase="Lembrete: $txt, $dia_frase$hora_frase. Ainda nao foi marcado como feito, nem desmarcado, nem excluido."

        fala "$frase"
        log "AVISO: $chave"
        command -v notify-send >/dev/null 2>&1 && \
            notify-send -u critical -a "KDu9 Agendar" \
                "Compromisso pendente" "$txt — $dia_frase$hora_frase" 2>/dev/null || true

        awk -F'\t' -v k="$chave" -v t="$agora" '
            BEGIN { feito = 0 }
            $1 == k { print k "\t" t; feito = 1; next }
            { print }
            END { if (!feito) print k "\t" t }
        ' "$ESTADO.novo" > "$ESTADO.novo.tmp" 2>/dev/null && \
            mv -f "$ESTADO.novo.tmp" "$ESTADO.novo" 2>/dev/null || true
        pendentes=$((pendentes + 1))
    done

    # limpa do estado o que não está mais na agenda e o que é muito antigo
    if [ -s "$ESTADO.novo" ]; then
        awk -F'\t' -v agora="$agora" -v limite="$((LEMBRETE_MAX_HORAS * 3600 + 86400))" \
            'NF >= 2 && (agora - $2) <= limite' "$ESTADO.novo" > "$ESTADO.novo2" 2>/dev/null && \
            mv -f "$ESTADO.novo2" "$ESTADO.novo" 2>/dev/null || true
        chmod 600 "$ESTADO.novo" 2>/dev/null || true
        mv -f "$ESTADO.novo" "$ESTADO" 2>/dev/null || true
    fi
    [ "$pendentes" -gt 0 ] && log "ciclo: $pendentes aviso(s)"
    return 0
}

# ---------------------------------------------------------------- comandos ---
case "${1:-}" in
    --parar)
        parar
        echo "Vigia da agenda parado."
        exit 0 ;;
    --uma-vez)
        verificar
        exit 0 ;;
    --ativo)
        printf '%s\n' "${LEMBRETE_ATIVO:-1}"
        exit 0 ;;
esac

# uma instância só (mkdir é atômico)
if ! mkdir "$LOCK" 2>/dev/null; then
    if pid_vivo "${LOCK}.pid"; then
        echo "O vigia da agenda já está rodando (pid $(cat "${LOCK}.pid"))."
        exit 0
    fi
    rm -rf "$LOCK" 2>/dev/null || true
    mkdir "$LOCK" 2>/dev/null || exit 0
fi
printf '%s\n' "$$" > "${LOCK}.pid"
trap 'rm -rf "$LOCK"; rm -f "${LOCK}.pid"' EXIT INT TERM

[ "${LEMBRETE_ATIVO:-1}" = "1" ] || { echo "Lembretes desligados na configuração."; exit 0; }

log "vigia iniciado (pid $$)"
while :; do
    [ -r "$CONF" ] && . "$CONF" 2>/dev/null || true
    if [ "${LEMBRETE_ATIVO:-1}" = "1" ]; then
        verificar
        sleep 60
    else
        log "lembretes desligados — vigia segue dormindo"
        sleep 300
    fi
done
