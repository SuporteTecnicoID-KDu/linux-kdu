# KDu9 Agendar

Agenda falada (Linux) em Bash + YAD: cria/edita/marca compromissos, mostra relatório, guarda backup automático e pode lembrar em voz alta até você resolver o item.

## O que faz
- Tela de agendamento (data/hora/texto), edição, marcar/desmarcar, excluir.
- Relatório de “ticados” (feitos/passados) e “agendados” (pendentes).
- Backup automático dos dados antes de mudanças.
- Lembrete em segundo plano (`kdu9-agenda-lembrete.sh`) com voz/notificação.
- Fala com fallback: usa `kdu_falar` (Piper/Cadu, se instalado) ou cai para `espeak-ng` / `espeak` / `spd-say`.

## Dependências
- Obrigatório: `bash`, `yad`, `python3` (utilitários básicos do sistema).
- Recomendado (voz): `espeak-ng` (ou `espeak` / `spd-say`).
- Integração opcional (ambiente KDu9): `kdu9-relatorio.sh` e `KDu9-Voz/kdu-falar.sh` (melhor relatório/voz). O script funciona no modo KDu9; para uso fora do KDu9, adapte os caminhos `KDU_DIR`/`KDU_RELATORIO` no topo do `kdu9-agendar.sh`.

## Instalar (rápido)
```bash
bash instalar.sh
```
Ou copie `kdu9-agendar.sh` e `kdu9-agenda-lembrete.sh` para uma pasta no seu PATH e execute `kdu9-agendar.sh`.

## Onde ficam os dados
Por padrão em `Agenda/Agendamentos/` (ao lado do script), ou em `~/.local/share/kdu9/Agenda/Agendamentos/` se a pasta do programa for somente leitura. **Não publique seus dados** (`Agendamentos/`, `Backups/`).

## Arquivos
- `kdu9-agendar.sh` — interface principal.
- `kdu9-agenda-lembrete.sh` — vigia/lembrete.
- `kdu9-agendar.desktop` — atalho de menu.
- `KDu9-Agendar.png` — ícone/imagem principal do Agendar.
- `KDu9-Agendar-Editar.png` — imagem de edição do Agendar.
- `instalar.sh` — instalação simples.

## Licença
GPL-3.0 (veja `LICENSE`).
