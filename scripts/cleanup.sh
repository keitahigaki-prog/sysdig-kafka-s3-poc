#!/bin/bash

# 検証環境のクリーンアップ

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "=========================================="
echo "Cleaning up Sysdig -> Kafka -> S3 PoC"
echo "=========================================="
echo ""

# Sysdig Agent の停止と削除
echo "Stopping Sysdig Agent..."
docker stop sysdig-agent 2>/dev/null || echo "Sysdig Agent not running"
docker rm sysdig-agent 2>/dev/null || echo "Sysdig Agent container not found"

# Docker Compose サービスの停止
echo ""
echo "Stopping Docker Compose services..."
cd "$PROJECT_ROOT"
docker-compose down -v

echo ""
echo "✓ Cleanup completed"
echo ""
echo "Note: S3 bucket and data are preserved."
echo "To delete S3 data, run:"
echo "  aws s3 rm s3://\$S3_BUCKET_NAME --recursive"
echo "  aws s3 rb s3://\$S3_BUCKET_NAME"
