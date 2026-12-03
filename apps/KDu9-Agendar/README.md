# KDu9 Agendar

**Agenda falada, com relatório no padrão KDu9, marcação em lote e backups automáticos.**

Aplicativo em shell + YAD, feito para o [GNU/Linux KDu9](https://github.com/SuporteTecnicoID-KDu/linux-kdu)
e compatível com qualquer GNU/Linux que tenha `bash` e `yad`.

## Recursos

- **Relatório de compromissos** com o tema Royal Blue do KDu9, dividido em
  **TICADOS** (já passaram ou foram marcados) e **AGENDADOS** (o que está por vir).
- **Novo agendamento** com data e hora opcional, validando data e hora.
- **Marcar como feito**, **Desmarcar** e **Excluir** em lote: abre a mesma tela
  bonita do relatório, com caixa de marcação em cada item.
- **Confirmação obrigatória** antes de excluir qualquer coisa; cancelar não altera nada.
- **Voz KDu9** (opcional): fala o nome do compromisso ao criar, marcar, desmarcar
  ou excluir. No KDu9 a voz já vem instalada; em outras distros o app funciona
  normalmente, só sem som.
- **Backups automáticos**: antes de cada mudança guarda os três arquivos em
  `Agendamentos/Backups/AAAA-MM-DD/HHMMSS-*.txt`, só quando o conteúdo muda.
  Depois de 30 dias (ou arquivos grandes) compacta sozinho em `.gz`.
- **Tela “Backups”**: lista as cópias, mostra uma prévia e restaura com
  confirmação — guardando antes a agenda atual.
- **Ouvir agenda**: lê o resumo em voz alta.
- **Lançador no desktop e no menu**, com um clique.

## Requisitos

- GNU/Linux com `bash` e `yad`;
- Para a voz: o módulo de voz do KDu9 (já incluído na distro);
- Para gerar/restaurar backups compactados: `gzip` (já vem em qualquer distro).

No Debian/Ubuntu/KDu9:

```bash
sudo apt install yad gzip
```

## Instalação — 1 clique

1. Extraia o pacote (`kdu9-agendar-1.1.0.tar.gz` ou `.zip`);
2. Clique **uma vez** em **`Instalar-KDu9-Agendar.desktop`**;
3. Na primeira vez o KDE pergunta se você confia no arquivo — confirme;
4. Pronto: o ícone **KDu9 Agendar** aparece no desktop e no menu.

Para remover: **`Desinstalar-KDu9-Agendar.desktop`** (também 1 clique). Os
compromissos são mantidos, a não ser que você use a opção `--tudo`.

## Instalação pelo terminal

```bash
cd kdu9-agendar
bash instalar.sh
```

O instalador **não usa root** e instala em:

```
~/.local/share/kdu9/KDu9-Agendar/
├── kdu9-agendar.sh
├── kdu9-relatorio.sh
├── themes/KDu9Royal/
├── icones/KDu9-Logo.png
└── Agendamentos/
    ├── kdu9-agenda.txt
    ├── kdu9-agenda-concluidos.txt
    ├── kdu9-agenda-reabertos.txt
    └── Backups/
```

Para instalar em outro lugar:

```bash
KDU9_PREFIX=/opt/kdu9 bash instalar.sh
```

Se você já usa a agenda na instalação central do KDu9
(`/opt/Scripts/Progs/KDu9-Sw-Center/Agenda/Agendamentos`), o instalador copia
os compromissos existentes **apenas se** a pasta nova estiver vazia.

## Como usar

- **Novo agendamento**: data no formato `AAAA-MM-DD`, hora opcional `HH:MM`.
- **Marcar como feito**: marque um ou vários e confirme em “Sim, marcar”.
- **Desmarcar**: mostra tudo o que está ticado (inclusive os que já passaram).
- **Excluir**: marque um ou vários; nada é apagado sem a confirmação.
- **Backups**: escolha uma cópia, veja a prévia e confirme a restauração.

## Desinstalação

```bash
bash desinstalar.sh          # remove o programa, mantém os compromissos
bash desinstalar.sh --tudo   # remove também os compromissos e backups
```

## Licença

GPL-3.0 — veja [LICENSE](LICENSE).

Projeto Linux KDu / Index Data — <https://www.indexdata.com.br>.
