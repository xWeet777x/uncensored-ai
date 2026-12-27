#!/bin/bash
set -e

echo "========================================="
echo "  Setup: IA Uncensored no Celular"
echo "========================================="

# Diretório de trabalho
WORKDIR="$HOME/uncensored-ai"
mkdir -p "$WORKDIR"
cd "$WORKDIR"

# ==============================
# 1. Compilar llama.cpp
# ==============================
echo ""
echo "[1/5] Compilando llama.cpp..."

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

# Verificar compilação
if [ ! -f "llama.cpp/build/bin/llama-server" ]; then
    echo "ERRO: llama-server não foi compilado!"
    exit 1
fi
echo "  llama.cpp compilado com sucesso."

# ==============================
# 2. Baixar modelo
# ==============================
echo ""
echo "[2/5] Baixando modelo Qwen4-35B-A3B Uncensored (AD-IQ2_XS)..."

mkdir -p models
cd models

MODEL_REPO="https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF/resolve/main"

# Baixar parte 1
if [ ! -f "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf" ]; then
    echo "  Baixando parte 1/2..."
    wget -O "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf" \
        "$MODEL_REPO/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf"
fi

# Baixar parte 2
if [ ! -f "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf" ]; then
    echo "  Baixando parte 2/2..."
    wget -O "Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf" \
        "$MODEL_REPO/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf"
fi

# Baixar Repair LoRA
if [ ! -f "Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf" ]; then
    echo "  Baixando Repair LoRA..."
    wget -O "Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf" \
        "$MODEL_REPO/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf"
fi

cd "$WORKDIR"
echo "  Modelo baixado com sucesso."

# ==============================
# 3. Instalar dependências Python
# ==============================
echo ""
echo "[3/5] Instalando dependências Python..."

pip install --upgrade pip
pip install -r requirements.txt

echo "  Dependências instaladas."

# ==============================
# 4. Configurar .env
# ==============================
echo ""
echo "[4/5] Configurando variáveis de ambiente..."

if [ ! -f ".env" ]; then
    cp .env.example .env
    echo "  Arquivo .env criado a partir do .env.example"
    echo "  EDITE o .env com seu token do Telegram e chat ID!"
else
    echo "  .env já existe, pulando."
fi

# ==============================
# 5. Criar scripts de inicialização
# ==============================
echo ""
echo "[5/5] Criando scripts de inicialização..."

# Script de start
cat > start.sh << 'STARTSCRIPT'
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
mkdir -p logs
nohup python3 bot.py > logs/bot.log 2>&1 &

echo ""
echo "========================================="
echo "  Tudo rodando!"
echo "  - llama-server: http://127.0.0.1:8080"
echo "  - Bot Telegram: rodando em background"
echo "========================================="
echo ""
echo "Para parar: pkill -f llama-server; pkill -f bot.py"
STARTSCRIPT

chmod +x start.sh

# Criar diretório de logs
mkdir -p logs

echo ""
echo "========================================="
echo "  Setup concluído!"
echo "========================================="
echo ""
echo "Próximos passos:"
echo "1. Edite o arquivo .env com seu token e chat ID"
echo "2. Execute: ./start.sh"
echo ""
echo "Comandos úteis:"
echo "  Ver logs do modelo: tail -f logs/llama-server.log"
echo "  Ver logs do bot:    tail -f logs/bot.log"
echo "  Parar tudo:         pkill -f llama-server; pkill -f bot.py"
echo ""