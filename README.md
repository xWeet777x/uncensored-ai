# IA Uncensored Grátis no Celular - 24/7

Setup completo de um agente de IA uncensored rodando em uma VM gratuita (Lightning AI), acessível pelo celular via Telegram, 24 horas por dia.

## O que isso faz

- Roda o modelo **Qwen4-35B-A3B Uncensored** (quantizado AD-IQ2_XS, ~24 GB) em CPU pura
- Acessível pelo **Telegram** (bot privado, só responde ao seu chat ID)
- Roda em **Lightning AI Studio** gratuito (4 vCPUs + 15 GB RAM, sem cartão)
- **24h de verdade**: máquina hiberna após 10 min ociosa; script reativa tudo em segundos
- Comando `/pensar` ativa modo de raciocínio para código

## Arquitetura

```
Celular (Telegram) → Bot Python (no Studio) → llama-server (localhost:8080) → Modelo GGUF
```

## Pré-requisitos

1. Conta Google (para login na Lightning AI)
2. Conta Telegram e acesso ao @BotFather
3. Seu Chat ID do Telegram (obtido via @userinfobot)

## Setup passo a passo

### Opção A: Um comando (recomendado)

No terminal do Studio, cole:

```bash
git clone https://github.com/xWeet777x/uncensored-ai.git && cd uncensored-ai && chmod +x bootstrap.sh && ./bootstrap.sh
```

O script vai pedir seu token e chat ID do Telegram e fazer tudo sozinho.

### Opção A2: Bootstrap manual (sem git)

Copie o conteúdo de `bootstrap.sh` e cole direto no terminal do Studio.

### Opção B: Passo a passo manual

1. Acesse https://platform.lightning.ai e faça login com Google
2. Crie um novo Studio na máquina **Default CPU** (gratuita)
3. No Telegram, crie bot via @BotFather e obtenha Chat ID via @userinfobot
4. Copie os arquivos do projeto para o Studio
5. Execute: `chmod +x setup.sh && ./setup.sh`
6. Edite `.env` com token e chat ID
7. Execute: `chmod +x start.sh && ./start.sh`
8. Abra o Telegram e converse com o bot

## Após hibernação

A máquina gratuita hiberna após 10 min ociosa. Para reativar:

1. Acesse o Studio na Lightning AI (acorda a máquina)
2. Execute `./start.sh` (sobe modelo + bot em segundos)

## Estrutura de arquivos

| Arquivo | Descrição |
|---------|-----------|
| `bootstrap.sh` | Script único: cria tudo, compila e baixa modelo |
| `setup.sh` | Script de instalação completa |
| `start.sh` | Script de inicialização (modelo + bot) |
| `bot.py` | Bot do Telegram |
| `requirements.txt` | Dependências Python |
| `.env.example` | Template de variáveis de ambiente |

## Notas

- O modelo ocupa ~24 GB de disco (2 partes de ~12 GB cada)
- Velocidade esperada: ~3 tok/s em CPU pura (contexto 32K)
- O modelo é uncensored (sem refusals)
- Repair LoRA melhora a qualidade das respostas
