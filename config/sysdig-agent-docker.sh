#!/bin/bash

# Sysdig Agent を Docker コンテナとして起動するスクリプト
# Local Forwarding を有効にして Kafka にデータを転送

set -e

# 環境変数の読み込み
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

if [ -f "$PROJECT_ROOT/config/.env" ]; then
    source "$PROJECT_ROOT/config/.env"
else
    echo "Error: .env file not found. Please copy .env.example to .env and configure it."
    exit 1
fi

# 必須環境変数のチェック
if [ -z "$SYSDIG_ACCESS_KEY" ]; then
    echo "Error: SYSDIG_ACCESS_KEY is not set"
    exit 1
fi

# Sysdig Agent コンテナの起動
docker run -d \
    --name sysdig-agent \
    --restart always \
    --privileged \
    --net host \
    --pid host \
    -e ACCESS_KEY="$SYSDIG_ACCESS_KEY" \
    -e COLLECTOR="$SYSDIG_COLLECTOR" \
    -e COLLECTOR_PORT="$SYSDIG_COLLECTOR_PORT" \
    -e TAGS="env:poc,destination:kafka-s3" \
    -v /var/run/docker.sock:/host/var/run/docker.sock \
    -v /dev:/host/dev \
    -v /proc:/host/proc:ro \
    -v /boot:/host/boot:ro \
    -v /lib/modules:/host/lib/modules:ro \
    -v /usr:/host/usr:ro \
    -v "$PROJECT_ROOT/config/dragent.yaml:/opt/draios/etc/dragent.yaml:ro" \
    --shm-size=512m \
    sysdig/agent:latest

echo "Sysdig Agent started successfully with Local Forwarding enabled"
echo "Check logs with: docker logs -f sysdig-agent"
