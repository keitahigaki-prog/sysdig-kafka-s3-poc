#!/bin/bash

# Kafka トピックのメッセージをモニタリング

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# 環境変数の読み込み
if [ -f "$PROJECT_ROOT/config/.env" ]; then
    source "$PROJECT_ROOT/config/.env"
fi

TOPIC="${1:-sysdig-events}"

echo "=========================================="
echo "Monitoring Kafka Topic: $TOPIC"
echo "Press Ctrl+C to stop"
echo "=========================================="
echo ""

docker exec -it kafka kafka-console-consumer \
    --bootstrap-server localhost:9092 \
    --topic "$TOPIC" \
    --from-beginning \
    --property print.key=true \
    --property print.timestamp=true \
    --max-messages 10
