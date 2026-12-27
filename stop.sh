#!/bin/bash
echo "Parando serviços..."
pkill -f llama-server 2>/dev/null || true
pkill -f "bot.py" 2>/dev/null || true
sleep 2
echo "Serviços parados."