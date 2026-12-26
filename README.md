# GNU/Linux KDu9 — Ion-Final

> Uma distribuição brasileira construída e mantida desde 2009 por um único desenvolvedor,
> agora com apoio de assistentes de IA (Muse e IAs by opencode).

**Site:** www.indexdata.com.br · **Projeto:** Linux KDu (Index Data)

## A história

O Linux KDu nasceu em 2009 como um projeto independente de SuporteTecnicoID,
voltado a trazer o GNU/Linux a usuários brasileiros com uma experiência amigável:
identidade visual própria (Royal Blue `#4169E1`), painéis de programas em YAD,
scripts shell com voz, sons e animações — tudo feito à mão, linha por linha,
durante mais de 15 anos.

## Linha do tempo — "Hoje-25-12-2026" -> 17 anos de evolução...

Cada versão abaixo existe fisicamente: **todos os DVDs originais estão preservados**.

| Era | Versões |
|---|---|
| O começo (2009) | KDu 0.5 · KDu Small · KDu Tools |
| Era XP/Vista | KDuXP · KDuVista · KDuXP 1.0nm |
| KDuXP 1.x | 1.1 · 1.2 · 1.3 · 1.5 · 1.8 · 1.9 |
| KDu 2.x–4.x | 2.0 · 2.1 · 2.2 · 2.3 · 2.5 · 2.6 · 3.0 · 3.5 · 4.0 |
| KDu 5.0–6.0 | 5.0 · 6.0 |
| KDu 7.0 | RV1 · RV2 · RV3 · RV4 · RV5 · RV6 · RV7 |
| KDu 8.0 | 8.0 |
| KDu 9.0 (atual) | 9.0 · RV1 · RV2 · RV3 ...· **RV5 — Ion-Final-Voz** |

*(e outras versões intermediárias no caminho)*

## O que é o KDu9-Ion-Final   (Rv5)

- **Base:** GNU/Linux (kernel custom 7.4) com KDE/Plasma
- **Remasterização própria:** scripts sobre `penguins-eggs` que transformam o
  sistema instalado numa ISO live instalável em poucos minutos
- **Instalador leve via rsync** — rápido, sem dependências pesadas
- **Central de Programas** com mais de 130 ferramentas em shell script:
  backup e recuperação de dados, criação de ISO (Remaster), máquinas virtuais
  (KVM), controle parental (Guardian-OS), tradutor, conversor de imagens,
  assistente de IA (Aider + Gemini) e muito mais
- **Assistente de IA integrado:** o Aider roca em modo gráfico (Streamlit),
  com gerenciamento de chave por projeto e multi-sessões

## Capturas atuais — KDu9 RV3

| Apresentação | Desktop |
|---|---|
| ![](imgs/KDu9_Apresentação.png) | ![](imgs/KDu9_Desktop.png) |

| Boot (splash) | Instalador |
|---|---|
| ![](imgs/KDu9_Boot.png) | ![](imgs/KDu9_Installer1.png) |

| Assistente IA (Gemini) | Identidade no terminal |
|---|---|
| ![](imgs/KDu9_Gemini.png) | ![](imgs/KDu9_Terminal-Show.png) |

| Remaster Relatorio na Rv5 — criação da ISO | DVD do KDuXP (acervo físico) |
|---|---|
| ![](imgs/KDu9-Remaster.png) | ![](imgs/DVD-KDuXP-InBox.jpeg) |

## KDu9 visto pela IA

Artes geradas por Gemini e Grok inspiradas no projeto — o futuro conversando
com 16 anos de história. Veja todas em [`imgs/arte-ia/`](imgs/arte-ia/).

## Galeria histórica — era KDuXP (2009–2012)

Sessenta telas reais preservadas da época do KDuXP 1.x — desktops, menus,
efeitos 3D, VMs, aplicativos da época. Veja todas em
[`imgs/historico-kduxp/`](imgs/historico-kduxp/).

| Desktop KDuXP 1.8 | Menu KDuXP 1.9.5 |
|---|---|
| ![](imgs/historico-kduxp/desktop-kduxp-1.8_3996938960_l.jpg) | ![](imgs/historico-kduxp/kduxpv195-7-menu_4169072306_l.jpg) |

| Efeitos 3D | Multiterminal Konsole |
|---|---|
| ![](imgs/historico-kduxp/kduxp-3d_4818519989_l.jpg) | ![](imgs/historico-kduxp/multiterminalkonsole_3996184261_l.jpg) |

## Manual

📖 **[Manual do KDu9](MANUAL.md)** — instalação (KDu9-Installer), primeiros
passos, ferramentas exclusivas, desempenho e remasterização. Também no
[wiki oficial do SourceForge](https://sourceforge.net/p/kduxp/wiki/Manual-do-KDu9/).

## Aplicativos

Ferramentas do KDu9 que também rodam em outros GNU/Linux, com instalador de
1 clique (sem root) e desinstalador:

| Aplicativo | O que faz | Repositório |
|---|---|---|
| **KDu9 Agendar** | Agenda falada, relatório Royal Blue, marcação em lote e backups automáticos | [github.com/SuporteTecnicoID-KDu/kdu9-agendar](https://github.com/SuporteTecnicoID-KDu/kdu9-agendar) |
| **KDu9 GitHub** | Painel gráfico para criar pastas, enviar arquivos e criar repositórios no GitHub | [github.com/SuporteTecnicoID-KDu/kdu9-github](https://github.com/SuporteTecnicoID-KDu/kdu9-github) |
| **KDu9 Fallback** | Fallback automático de modelos para OpenCode quando há limite/quota (429) | [github.com/SuporteTecnicoID-KDu/KDu9-Fallback](https://github.com/SuporteTecnicoID-KDu/KDu9-Fallback) |
| **KDu9 Resgate do GRUB** | Diagnóstico, backup e reparo do GRUB, patch de UUID e auditoria da ESP | [github.com/SuporteTecnicoID-KDu/KDu9-GRUB-Rescue](https://github.com/SuporteTecnicoID-KDu/KDu9-GRUB-Rescue) |

Veja [`apps/`](apps/) para instruções de instalação, requisitos e licença.

## Filosofia em código

Cada script segue o padrão KDu9: cabeçalho com origem histórica, identidade
Royal Blue, terminal xterm oficial e interface YAD. Exemplo real do projeto:

```bash
# Projeto          : Linux KDu9-Ion-Final (Index Data)
# Identidade       : Royal Blue (#4169E1) | Terminal: xterm (Oficial KDu)
```

## Apoie o projeto

**PLK — Projeto Linux KDu**, mantido desde 2009 na
[www.indexdata.com.br](https://www.indexdata.com.br) pelo **SuporteTecnicoID**.

Software livre, gratuito e independente. Se o GNU/Linux KDu te ajudar, considere
apoiar o projeto e os serviços da Index Data.

## Licença

Scripts próprios do KDu9 seguem a licença do projeto; componentes de terceiros
(penguins-eggs, KDE, Debian/Ubuntu base) mantêm suas licenças originais.
