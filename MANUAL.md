# Manual do GNU/Linux KDu

> Versão 0.1 – agosto/2026 — manual em atualização contínua, baseado no uso do
> **KDu9-Ion-Final Rv3-Optimized** (kernel 7.1.x, KDE Plasma 6).
>
> Também disponível no wiki oficial: [SourceForge — Manual do KDu9](https://sourceforge.net/p/kduxp/wiki/Manual-do-KDu9/)

## 1. Apresentação

Distribuição brasileira criada em **2009 pela Index Data**, baseada em
Ubuntu/KDE neon, com Plasma personalizado, tema próprio e ferramentas
exclusivas.

**Filosofia:** *"Fácil, Bonito, Poderoso — e funcional primeiro, novidade depois."*

## 2. Instalação

- **Download:** ISO híbrida de ~6 GB na pasta KDu-9.0 (aba Files do SourceForge)
- **Gravação:** pen drive via `dd`, Ventoy ou outro gravador
- **KDu9-Installer:** assistente próprio, roda pela sessão Live; guia o
  particionamento, define flags EFI/BIOS automaticamente e blinda o bootloader
  em UEFI e Legacy
- **Tempo:** ~3 min em máquina boa; ~15 min em HP Pavilion com 4 GB RAM e HD de 120 GB
- **Live:** usuário `live` / senha `evolution` (root: `root`/`evolution`)

## 3. Primeiros passos

- KDE Plasma 6 (Wayland) com tema KDu (Oxygen, ícones ubudao-style)
- **Central de Programas KDu** (Sw-Center) com instaladores próprios
- Menu com atalhos para Cleanup, Remaster, VM-Manager e FaQ-Find

## 4. Ferramentas exclusivas

| Ferramenta | O que faz |
|---|---|
| **KDu9-Cleanup-OS** | Limpeza segura (caches, históricos, pacotes, lixeiras); confirma tudo em tela antes de agir |
| **KDu9-Remaster** | Gera ISO do próprio sistema (penguins-eggs em modo clone); a partir da v4.3.0 oferece modos Interativo e Autônomo, com relatório final (nome, data, tamanho, MD5, tempo) |
| **FaQ-Find** | Busca/FAQ rápida de soluções dentro do sistema |
| **KDu9-VM-Manager** | Gerenciador de máquinas virtuais para testar ISOs |
| **Guardian-OS / Cadastro de OSs** | Proteção e gestão de ordens de serviço |

## 5. Desempenho e manutenção

- **zram padrão** (lz4, prioridade 100) — swap comprimido na RAM, evita
  travamentos sem usar disco
- Boot de **26–31 s** em notebooks comuns (13 s do GRUB ao desktop)
- Atualizações normais do Ubuntu/neon; kernel série 7.x mantido pelo projeto
- APT configurado para não acumular cache de pacotes

## 6. Remasterização

Qualquer usuário pode gerar sua própria ISO personalizada. Fluxo tradicional
com 3 pen drives: o estável, o de testes e o de dev —

> *"Nunca se fica sem mídia de boot."*

## 7. FAQ

Seção em construção.

## 8. Apoie o projeto

Sistema gratuito mantido há 17 anos, sustentado pelos serviços prestados com as
próprias ferramentas. Formas de apoio em breve — veja
[www.indexdata.com.br](https://www.indexdata.com.br).
