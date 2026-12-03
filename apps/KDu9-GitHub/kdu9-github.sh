#!/usr/bin/env bash
# ==========================================================================
# Projeto          : Linux KDu9 (Index Data)
# Script           : kdu9-github — painel gráfico do GitHub
# --------------------------------------------------------------------------
# Serve para o DONO do projeto organizar o GitHub sem decorar comandos:
#   • lista os repositórios da conta;
#   • cria pasta dentro de um repositório (com .gitkeep);
#   • envia um ou vários arquivos para uma pasta;
#   • cria repositório novo;
#   • mostra o que já existe numa pasta;
#   • NÃO grava o token no disco por padrão: ele fica só na memória, porque
#     esta máquina é a MASTER e os clones não podem herdar o token. Quem quiser
#     guardar precisa marcar a caixa "Guardar neste computador" (fica em
#     ~/.config/kdu9/github.token, permissão 600).
#     Alternativa sem arquivo: exportar KDU9_GITHUB_TOKEN antes de abrir.
#
# Requisitos: bash, yad, curl, jq (todos presentes no KDu9).
# Uso: kdu9-github.sh   (ou duplo clique no ícone)
#
# Token: crie em https://github.com/settings/tokens
#        marque o escopo "repo" (clássico) ou Contents: Read and write (fine-grained).
# ==========================================================================
set -u

APP="KDu9 • GitHub"
CONF_DIR="$HOME/.config/kdu9"
TOKEN_FILE="$CONF_DIR/github.token"
API="https://api.github.com"
TEMA_DIR="/opt/Scripts/Progs/KDu9-Sw-Center/KDu9-GRUB-Rescue"
[ -d "$TEMA_DIR/themes/KDu9Royal" ] && export XDG_DATA_DIRS="$TEMA_DIR:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export GTK_THEME="${KDU9_REL_TEMA:-KDu9Royal}"

command -v yad >/dev/null 2>&1 || { echo "yad não encontrado." >&2; exit 1; }
command -v jq  >/dev/null 2>&1 || { echo "jq não encontrado (sudo apt install jq)." >&2; exit 1; }

ok()    { yad --info --title="$APP" --text="$1" --width=420 --center >/dev/null 2>&1; }
erro()  { yad --error --title="$APP" --text="$1" --width=520 --center >/dev/null 2>&1; }
pergunta() { yad --question --title="$APP" --text="$1" --width=460 --center >/dev/null 2>&1; }

# ---------------------------------------------------------------- token -----
token_pedir() {
    local dados t guardar
    dados=$(yad --form --title="$APP — token" --center --width=620 \
        --text="Cole o token do GitHub.\n\nCrie em: github.com/settings/tokens\nEscopo necessário: <b>repo</b> (clássico) ou Contents: Read and write (fine-grained).\n\nO token fica <b>somente na memória</b> e vale até fechar o painel.\nSe guardar no disco, ele vai junto com clones desta máquina." \
        --field="Token:H" \
        --field="Guardar neste computador (não use em máquina que vira clone):CHK" \
        --separator='\t' 2>/dev/null) || return 1
    IFS=$'\t' read -r t guardar <<< "$dados"
    t="$(printf '%s' "$t" | tr -d '[:space:]')"
    [ -n "$t" ] || return 1
    TOKEN="$t"
    if [ "$guardar" = "TRUE" ]; then
        mkdir -p "$CONF_DIR"; chmod 700 "$CONF_DIR" 2>/dev/null || true
        ( umask 077; printf '%s' "$TOKEN" > "$TOKEN_FILE" )
        chmod 600 "$TOKEN_FILE"
    else
        rm -f "$TOKEN_FILE"
    fi
    token_validar
}

token_carregar() {
    TOKEN="${KDU9_GITHUB_TOKEN:-}"
    if [ -z "$TOKEN" ] && [ -s "$TOKEN_FILE" ]; then
        TOKEN="$(tr -d '[:space:]' < "$TOKEN_FILE")"
    fi
    [ -n "$TOKEN" ] || return 1
    token_validar
}

token_validar() {
    local r
    r=$(api GET /user) || return 1
    USUARIO="$(printf '%s' "$r" | jq -r '.login // empty')"
    [ -n "$USUARIO" ]
}

# ---------------------------------------------------------------- API -------
# api METODO CAMINHO [json]  → imprime o corpo; retorna !=0 em erro HTTP.
api() {
    local metodo="$1" caminho="$2" corpo="${3:-}" saida codigo
    local args=(-sS -X "$metodo" -H "Authorization: Bearer $TOKEN"
                -H "Accept: application/vnd.github+json"
                -H "User-Agent: KDu9-GitHub")
    [ -n "$corpo" ] && args+=(-H "Content-Type: application/json" -d "$corpo")
    saida=$(curl "${args[@]}" -w $'\n%{http_code}' "$API$caminho" 2>/dev/null) || {
        erro "Sem conexão com o GitHub.\nVerifique a internet e tente de novo."; return 1; }
    codigo="${saida##*$'\n'}"
    saida="${saida%$'\n'*}"
    if [ "${codigo:0:1}" != "2" ]; then
        local msg
        msg=$(printf '%s' "$saida" | jq -r '.message? // empty' 2>/dev/null)
        [ -n "$msg" ] || msg="$saida"
        erro "O GitHub respondeu $codigo.\n\n$msg"
        return 1
    fi
    printf '%s' "$saida"
}

# ---------------------------------------------------------------- escolhas --
escolher_repo() {
    local json linhas
    json=$(api GET "/user/repos?per_page=100&sort=updated") || return 1
    linhas=$(printf '%s' "$json" | jq -r '.[] | [.full_name, (if .private then "privado" else "público" end), (.updated_at[0:10])] | @tsv')
    [ -n "$linhas" ] || { erro "Esta conta não tem repositórios."; return 1; }
    local sel
    sel=$(printf '%s\n' "$linhas" | yad --list --title="$APP — escolha o repositório" \
        --center --width=700 --height=420 \
        --text="Escolha o repositório e clique em <b>Abrir</b>:" \
        --column="Repositório" --column="Tipo" --column="Atualizado" \
        --separator='\t' --print-column=1 --no-headers 2>/dev/null) || return 1
    printf '%s' "${sel%%$'\t'*}"
}

escolher_pasta() { # dono/repo → pasta (vazia = raiz)
    local repo="$1" p
    p=$(yad --entry --title="$APP — pasta de destino" --center --width=560 \
        --text="Repositório: <b>$repo</b>\n\nDigite a pasta de destino.\nDeixe vazio para a raiz. Exemplos:\n  apps/KDu9-Agendar\n  docs/imagens" \
        --separator='' 2>/dev/null) || return 1
    printf '%s' "$(printf '%s' "$p" | sed 's|^/*||; s|/*$||')"
}

# ---------------------------------------------------------------- ações -----
acao_listar_repos() {
    local json sel
    json=$(api GET "/user/repos?per_page=100&sort=updated") || return 1
    sel=$(printf '%s' "$json" | jq -r '.[] | [.full_name, (if .private then "privado" else "público" end), (.updated_at[0:10]), (.html_url)] | @tsv' |
        yad --list --title="$APP — repositórios de $USUARIO" --center --width=900 --height=460 \
            --text="Repositórios da conta <b>$USUARIO</b>. Dê dois cliques (ou selecione e <b>Abrir</b>) para ir ao site." \
            --column="Repositório" --column="Tipo" --column="Atualizado" --column="Endereço" \
            --separator='\t' --print-column=4 --no-headers 2>/dev/null) || return 0
    [ -n "$sel" ] && xdg-open "$sel" >/dev/null 2>&1 &
    return 0
}

acao_criar_pasta() {
    local repo pasta corpo
    repo=$(escolher_repo) || return 0
    [ -n "$repo" ] || return 0
    pasta=$(escolher_pasta "$repo") || return 0
    [ -n "$pasta" ] || { erro "Digite o nome da pasta."; return 0; }
    corpo=$(jq -n --arg m "KDu9: cria pasta $pasta" --arg c "$(printf '%s' 'Pasta criada pelo painel KDu9.' | base64 -w0)" \
        '{message:$m, content:$c}')
    api PUT "/repos/$repo/contents/$pasta/.gitkeep" "$corpo" >/dev/null || return 0
    ok "Pasta criada:\n\n$repo/$pasta"
}

acao_enviar_arquivos() {
    local repo pasta arquivos f nome destino corpo sha
    repo=$(escolher_repo) || return 0
    [ -n "$repo" ] || return 0
    pasta=$(escolher_pasta "$repo") || return 0
    arquivos=$(yad --file --multiple --title="$APP — escolha os arquivos" --center \
        --width=900 --height=560 --filename="$HOME/" \
        --separator='\n' 2>/dev/null) || return 0
    [ -n "$arquivos" ] || return 0

    local total=0 falhas=0
    while IFS= read -r f; do
        [ -f "$f" ] || continue
        nome="$(basename "$f")"
        destino="${pasta:+$pasta/}$nome"
        total=$((total+1))
        sha=$(api GET "/repos/$repo/contents/$destino" 2>/dev/null | jq -r '.sha // empty')
        if [ -n "$sha" ]; then
            pergunta "Já existe <b>$destino</b>.\n\nSubstituir pela versão escolhida?" || continue
        fi
        corpo=$(jq -n --arg m "KDu9: envia $nome" \
                      --arg c "$(base64 -w0 < "$f")" \
                      --arg s "$sha" \
                      '{message:$m, content:$c} + (if $s != "" then {sha:$s} else {} end)')
        if api PUT "/repos/$repo/contents/$destino" "$corpo" >/dev/null; then
            printf '  ok   %s\n' "$destino"
        else
            falhas=$((falhas+1))
        fi
    done <<< "$arquivos"
    ok "Envio concluído.\n\nArquivos: $total\nFalhas: $falhas\n\nDestino: $repo/${pasta:-/}"
}

acao_criar_repo() {
    local dados nome desc priv corpo
    dados=$(yad --form --title="$APP — novo repositório" --center --width=620 \
        --text="Cria um repositório na conta <b>$USUARIO</b>." \
        --field="Nome" --field="Descrição" --field="Privado?:CHK" \
        --separator='\t' 2>/dev/null) || return 0
    IFS=$'\t' read -r nome desc priv <<< "$dados"
    nome="$(printf '%s' "$nome" | tr -d '[:space:]')"
    [ -n "$nome" ] || { erro "Digite o nome do repositório."; return 0; }
    [ "$priv" = "TRUE" ] && priv=true || priv=false
    corpo=$(jq -n --arg n "$nome" --arg d "$desc" --argjson p "$priv" \
        '{name:$n, description:$d, private:$p, auto_init:true}')
    api POST /user/repos "$corpo" >/dev/null || return 0
    ok "Repositório criado:\n\n$USUARIO/$nome"
}

acao_ver_conteudo() {
    local repo pasta json sel
    repo=$(escolher_repo) || return 0
    [ -n "$repo" ] || return 0
    pasta=$(escolher_pasta "$repo") || return 0
    json=$(api GET "/repos/$repo/contents/${pasta}") || return 0
    if printf '%s' "$json" | jq -e 'type=="array"' >/dev/null 2>&1; then
        sel=$(printf '%s' "$json" | jq -r '.[] | [.name, (if .type=="dir" then "pasta" else "arquivo" end), (if .type=="dir" then "-" else ((.size/1024*10|round)/10|tostring)+" KB" end)] | @tsv' |
            yad --list --title="$APP — $repo/${pasta:-/}" --center --width=760 --height=460 \
                --text="Conteúdo de <b>$repo/${pasta:-/}</b>" \
                --column="Nome" --column="Tipo" --column="Tamanho" --no-headers 2>/dev/null) || return 0
    else
        ok "É um arquivo:\n\n$repo/${pasta}\n\n$(printf '%s' "$json" | jq -r '.size|tostring') bytes"
    fi
}

# ---------------------------------------------------------------- menu ------
menu() {
    local escolha
    while :; do
        escolha=$(yad --list --title="$APP — $USUARIO" --center --width=680 --height=430 \
            --text="<b>O que você quer fazer?</b>\nSelecione e clique em <b>Executar</b>." \
            --column="Ação" --column="Para que serve" --no-headers --print-column=1 \
            --separator='\t' \
            --button="Sair:1" --button="Trocar token:2" --button="Executar:0" \
            -- "Repositórios"$'\t'"Ver meus repositórios e abrir no navegador" \
            -- "Criar pasta"$'\t'"Cria uma pasta dentro de um repositório" \
            -- "Enviar arquivos"$'\t'"Envia um ou vários arquivos para uma pasta" \
            -- "Criar repositório"$'\t'"Cria um repositório novo na conta" \
            -- "Ver conteúdo"$'\t'"Mostra pastas e arquivos de um repositório" 2>/dev/null)
        local rc=$?
        case "$rc" in
            1|252) exit 0 ;;
            2) token_pedir || true; continue ;;
        esac
        [ -n "$escolha" ] || continue
        case "${escolha%%$'\t'*}" in
            "Repositórios")      acao_listar_repos ;;
            "Criar pasta")       acao_criar_pasta ;;
            "Enviar arquivos")   acao_enviar_arquivos ;;
            "Criar repositório") acao_criar_repo ;;
            "Ver conteúdo")      acao_ver_conteudo ;;
        esac
    done
}

# Só abre a interface quando executado; permite testar as funções com `source`.
TOKEN=""; USUARIO=""
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    token_carregar || token_pedir || exit 0
    menu
fi
