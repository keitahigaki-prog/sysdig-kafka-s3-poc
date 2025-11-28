#!/bin/bash

# Kafka Connect のコネクタステータスを確認

set -e

echo "=========================================="
echo "Kafka Connect Status"
echo "=========================================="
echo ""

# コネクタ一覧
echo "Registered Connectors:"
curl -s http://localhost:8083/connectors | jq .

echo ""
echo "=========================================="
echo "S3 Sink Connector Details:"
echo "=========================================="

# S3 Sink Connector の詳細
curl -s http://localhost:8083/connectors/sysdig-s3-sink | jq .

echo ""
echo "=========================================="
echo "Connector Status:"
echo "=========================================="

# コネクタのステータス
curl -s http://localhost:8083/connectors/sysdig-s3-sink/status | jq .

echo ""
echo "=========================================="
echo "Connector Tasks:"
echo "=========================================="

# タスクの状態
curl -s http://localhost:8083/connectors/sysdig-s3-sink/tasks | jq .

echo ""
echo "To restart the connector:"
echo "  curl -X POST http://localhost:8083/connectors/sysdig-s3-sink/restart"
echo ""
echo "To delete the connector:"
echo "  curl -X DELETE http://localhost:8083/connectors/sysdig-s3-sink"
