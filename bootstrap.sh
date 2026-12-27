#!/bin/bash
# ============================================================
# bootstrap.sh — Instalação completa com UM ÚNICO paste
# ============================================================
# Cole este script inteiro no terminal do Studio da Lightning AI.
# Ele cria todos os arquivos, baixa o modelo, compila o llama.cpp
# e configura o bot. Só vai pedir o token e chat ID do Telegram.
# ============================================================

set -e

WORKDIR="$HOME/uncensored-ai"
mkdir -p "$WORKDIR"
cd "$WORKDIR"

echo "========================================="
echo "  IA Uncensored — Bootstrap Completo"
echo "========================================="
echo ""

# ============================================================
# 1. Criar todos os arquivos do projeto
# ============================================================
echo "[1/3] Criando arquivos do projeto..."

# ---------- requirements.txt ----------
cat > requirements.txt << 'REQEOF'
python-telegram-bot>=21.0
httpx>=0.27.0
REQEOF

# ---------- .env (interativo) ----------
echo ""
echo "Preciso de 2 informações do Telegram:"
echo ""
read -p "  Token do bot (do @BotFather): " TG_TOKEN
read -p "  Seu Chat ID (do @userinfobot): " TG_CHATID

cat > .env << ENVEOF
TELEGRAM_BOT_TOKEN=$TG_TOKEN
TELEGRAM_CHAT_ID=$TG_CHATID
LLAMA_URL=http://127.0.0.1:8080
MAX_TOKENS=2048
TEMPERATURE=0.7
ENVEOF

echo "  .env criado."

# ---------- bot.py ----------
cat > bot.py << 'BOTEOF'
#!/usr/bin/env python3
"""Bot do Telegram que conversa com o modelo Qwen4-35B-A3B Uncensored via llama.cpp."""

import os
import logging
import asyncio
from pathlib import Path

import httpx
from telegram import Update
from telegram.ext import Application, CommandHandler, MessageHandler, filters, ContextTypes

# Carregar .env
env_path = Path(__file__).parent / ".env"
if env_path.exists():
    for line in env_path.read_text().splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            key, val = line.split("=", 1)
            os.environ.setdefault(key.strip(), val.strip())

# Configuração
TELEGRAM_BOT_TOKEN = os.environ.get("TELEGRAM_BOT_TOKEN", "")
TELEGRAM_CHAT_ID = os.environ.get("TELEGRAM_CHAT_ID", "")
LLAMA_URL = os.environ.get("LLAMA_URL", "http://127.0.0.1:8080")
MAX_TOKENS = int(os.environ.get("MAX_TOKENS", "2048"))
TEMPERATURE = float(os.environ.get("TEMPERATURE", "0.7"))

logging.basicConfig(
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    level=logging.INFO,
)
logger = logging.getLogger(__name__)

# Estado por chat: modo pensar
thinking_mode: dict[int, bool] = {}


def is_authorized(chat_id: int) -> bool:
    """Verifica se o chat_id está autorizado."""
    if not TELEGRAM_CHAT_ID:
        return True  # Se não configurado, permite todos (dev)
    return str(chat_id) == str(TELEGRAM_CHAT_ID)


async def call_llama(messages: list[dict], temperature: float = TEMPERATURE) -> str:
    """Chama o llama-server e retorna a resposta."""
    payload = {
        "messages": messages,
        "temperature": temperature,
        "max_tokens": MAX_TOKENS,
        "stream": False,
    }
    async with httpx.AsyncClient(timeout=300.0) as client:
        resp = await client.post(f"{LLAMA_URL}/v1/chat/completions", json=payload)
        resp.raise_for_status()
        data = resp.json()
        return data["choices"][0]["message"]["content"]


async def start_command(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Comando /start."""
    if not is_authorized(update.effective_chat.id):
        await update.message.reply_text("Acesso não autorizado.")
        return
    await update.message.reply_text(
        "Olá! Sou seu assistente de IA uncensored.\n\n"
        "Comandos:\n"
        "/pensar - Ativa modo de raciocínio (para código)\n"
        "/normal - Desativa modo de raciocínio\n"
        "/status - Verifica se o modelo está online\n"
        "/limpar - Limpa o histórico da conversa\n\n"
        "Basta enviar uma mensagem para conversar."
    )


async def pensar_command(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Ativa modo de raciocínio."""
    if not is_authorized(update.effective_chat.id):
        return
    thinking_mode[update.effective_chat.id] = True
    await update.message.reply_text(
        "🧠 Modo pensar ativado. Vou raciocinar passo a passo antes de responder."
    )


async def normal_command(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Desativa modo de raciocínio."""
    if not is_authorized(update.effective_chat.id):
        return
    thinking_mode[update.effective_chat.id] = False
    await update.message.reply_text("Modo normal ativado.")


async def status_command(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Verifica status do modelo."""
    if not is_authorized(update.effective_chat.id):
        return
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.get(f"{LLAMA_URL}/health")
            if resp.status_code == 200:
                await update.message.reply_text("✅ Modelo online e pronto.")
            else:
                await update.message.reply_text(f"⚠️ Modelo respondeu com status {resp.status_code}")
    except Exception as e:
        await update.message.reply_text(f"❌ Modelo offline: {e}")


async def limpar_command(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Limpa histórico da conversa."""
    if not is_authorized(update.effective_chat.id):
        return
    context.user_data.pop("history", None)
    await update.message.reply_text("🧹 Histórico limpo.")


async def handle_message(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Processa mensagens de texto."""
    chat_id = update.effective_chat.id
    if not is_authorized(chat_id):
        await update.message.reply_text("Acesso não autorizado.")
        return

    user_text = update.message.text
    if not user_text:
        return

    # Mostrar "digitando..."
    await update.message.chat.send_action("typing")

    # Montar histórico
    history = context.user_data.get("history", [])
    is_thinking = thinking_mode.get(chat_id, False)

    system_prompt = (
        "Você é um assistente de IA útil e direto. Responda em português."
    )
    if is_thinking:
        system_prompt += (
            "\n\nAntes de responder, pense passo a passo sobre o problema. "
            "Mostre seu raciocínio de forma clara e estruturada. "
            "Depois dê a resposta final."
        )

    messages = [{"role": "system", "content": system_prompt}]
    messages.extend(history)
    messages.append({"role": "user", "content": user_text})

    try:
        response = await call_llama(messages)

        # Salvar no histórico (limitar a 20 mensagens)
        history.append({"role": "user", "content": user_text})
        history.append({"role": "assistant", "content": response})
        if len(history) > 20:
            history = history[-20:]
        context.user_data["history"] = history

        # Enviar resposta (dividir se muito longa)
        await send_long_message(update, response)

    except httpx.TimeoutException:
        await update.message.reply_text("⏱️ Timeout: o modelo demorou demais. Tente uma pergunta mais curta.")
    except Exception as e:
        logger.error(f"Erro ao chamar modelo: {e}")
        await update.message.reply_text(f"❌ Erro: {e}")


async def send_long_message(update: Update, text: str):
    """Envia mensagem longa dividindo em partes."""
    MAX_LEN = 4000
    if len(text) <= MAX_LEN:
        await update.message.reply_text(text)
        return

    # Dividir em chunks
    chunks = []
    current = ""
    for line in text.split("\n"):
        if len(current) + len(line) + 1 > MAX_LEN:
            if current:
                chunks.append(current)
            current = line
        else:
            current += ("\n" if current else "") + line
    if current:
        chunks.append(current)

    for chunk in chunks:
        await update.message.reply_text(chunk)


def main():
    if not TELEGRAM_BOT_TOKEN:
        logger.error("TELEGRAM_BOT_TOKEN não configurado!")
        return

    app = Application.builder().token(TELEGRAM_BOT_TOKEN).build()

    app.add_handler(CommandHandler("start", start_command))
    app.add_handler(CommandHandler("pensar", pensar_command))
    app.add_handler(CommandHandler("normal", normal_command))
    app.add_handler(CommandHandler("status", status_command))
    app.add_handler(CommandHandler("limpar", limpar_command))
    app.add_handler(MessageHandler(filters.TEXT & ~filters.COMMAND, handle_message))

    logger.info("Bot iniciado. Aguardando mensagens...")
    app.run_polling(allowed_updates=Update.ALL_TYPES)


if __name__ == "__main__":
    main()
BOTEOF

# ---------- start.sh ----------
cat > start.sh << 'STARTEOF'
#!/bin/bash
set -e

WORKDIR="$HOME/uncensored-ai"
cd "$WORKDIR"

# Carregar variáveis de ambiente
if [ -f ".env" ]; then
    export $(grep -v '^#' .env | xargs)
fi

# Verificar token
if [ -z "$TELEGRAM_BOT_TOKEN" ]; then
    echo "ERRO: TELEGRAM_BOT_TOKEN não definido!"
    echo "Edite o arquivo .env"
    exit 1
fi

if [ -z "$TELEGRAM_CHAT_ID" ]; then
    echo "ERRO: TELEGRAM_CHAT_ID não definido!"
    echo "Edite o arquivo .env"
    exit 1
fi

echo "Iniciando llama-server..."

# Matar processos anteriores
pkill -f llama-server 2>/dev/null || true
pkill -f "bot.py" 2>/dev/null || true
sleep 2

mkdir -p logs

# Iniciar llama-server em background
nohup ./llama.cpp/build/bin/llama-server \
    -m models/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf \
    --lora models/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf \
    -c 32768 \
    --cache-type-k q8_0 \
    --cache-type-v q8_0 \
    -ngl 99 \
    -ot per_layer_token_embd.weight=CPU \
    --host 127.0.0.1 \
    --port 8080 \
    > logs/llama-server.log 2>&1 &

echo "Aguardando llama-server iniciar..."
sleep 10

# Verificar se está rodando
for i in $(seq 1 30); do
    if curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then
        echo "llama-server pronto!"
        break
    fi
    echo "  Aguardando... ($i/30)"
    sleep 5
done

if ! curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then
    echo "ERRO: llama-server não iniciou!"
    echo "Verifique logs/llama-server.log"
    exit 1
fi

echo "Iniciando bot do Telegram..."
nohup python3 bot.py > logs/bot.log 2>&1 &

echo ""
echo "========================================="
echo "  Tudo rodando!"
echo "  - llama-server: http://127.0.0.1:8080"
echo "  - Bot Telegram: rodando em background"
echo "========================================="
echo ""
echo "Para parar: ./stop.sh"
STARTEOF

# ---------- stop.sh ----------
cat > stop.sh << 'STOPEOF'
#!/bin/bash
echo "Parando serviços..."
pkill -f llama-server 2>/dev/null || true
pkill -f "bot.py" 2>/dev/null || true
sleep 2
echo "Serviços parados."
STOPEOF

chmod +x start.sh stop.sh

echo "  Arquivos criados."

# ============================================================
# 2. Compilar llama.cpp e baixar modelo
# ============================================================
echo ""
echo "[2/3] Compilando llama.cpp e baixando modelo..."
echo "Isso pode demorar (download ~24 GB)."
echo ""

# Compilar llama.cpp
if [ ! -d "llama.cpp" ]; then
    git clone https://github.com/ggml-org/llama.cpp.git
fi

cd llama.cpp
git pull
mkdir -p build
cd build
cmake .. -DCMAKE_BUILD_TYPE=Release
make -j$(nproc)
cd "$WORKDIR"

if [ ! -f "llama.cpp/build/bin/llama-server" ]; then
    echo "ERRO: llama-server não foi compilado!"
    exit 1
fi
echo "  llama.cpp compilado com sucesso."

# Baixar modelo
mkdir -p models
cd models

MODEL_REPO="https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF/resolve/main"

if [ ! -f "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf" ]; then
    echo "  Baixando parte 1/2..."
    wget -O "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf" \
        "$MODEL_REPO/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf"
fi

if [ ! -f "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf" ]; then
    echo "  Baixando parte 2/2..."
    wget -O "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf" \
        "$MODEL_REPO/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf"
fi

if [ ! -f "Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf" ]; then
    echo "  Baixando Repair LoRA..."
    wget -O "Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf" \
        "$MODEL_REPO/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf"
fi

cd "$WORKDIR"
echo "  Modelo baixado com sucesso."

# ============================================================
# 3. Instalar dependências Python e finalizar
# ============================================================
echo ""
echo "[3/3] Instalando dependências Python..."

pip install --upgrade pip
pip install -r requirements.txt

mkdir -p logs

echo ""
echo "========================================="
echo "  Setup concluído com sucesso!"
echo "========================================="
echo ""
echo "Para iniciar (modelo + bot):"
echo "  ./start.sh"
echo ""
echo "Para parar:"
echo "  ./stop.sh"
echo ""
echo "Após hibernação, basta rodar ./start.sh de novo."
echo ""