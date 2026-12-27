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