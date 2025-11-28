#!/bin/bash

# Kafka にテストイベントを送信（Sysdig Agent なしで動作確認）

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# 環境変数の読み込み
if [ -f "$PROJECT_ROOT/config/.env" ]; then
    source "$PROJECT_ROOT/config/.env"
fi

TOPIC="${KAFKA_TOPIC:-sysdig-events}"

echo "=========================================="
echo "Sending Test Event to Kafka"
echo "Topic: $TOPIC"
echo "=========================================="
echo ""

# テストイベントの生成
TEST_EVENT=$(cat <<EOF
{
  "timestamp": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "event_type": "test_event",
  "hostname": "test-host",
  "container_id": "test-container-123",
  "message": "This is a test event from send-test-event.sh",
  "severity": "info",
  "metadata": {
    "source": "manual_test",
    "test_id": "$(uuidgen)",
    "environment": "poc"
  }
}
EOF
)

echo "Sending event:"
echo "$TEST_EVENT" | jq .
echo ""

# Kafka にイベントを送信
echo "$TEST_EVENT" | docker exec -i kafka kafka-console-producer \
    --bootstrap-server localhost:9092 \
    --topic "$TOPIC"

echo ""
echo "✓ Test event sent successfully"
echo ""
echo "To verify:"
echo "1. Check Kafka messages: ./scripts/monitor-kafka.sh"
echo "2. Check S3 after ~1 minute: ./scripts/check-s3-data.sh"
echo "3. View Kafka UI: http://localhost:8080"
