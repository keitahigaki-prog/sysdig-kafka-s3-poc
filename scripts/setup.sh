#!/bin/bash

# Sysdig -> Kafka -> S3 検証環境セットアップスクリプト

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "=========================================="
echo "Sysdig -> Kafka -> S3 PoC Setup"
echo "=========================================="
echo ""

# 1. 環境変数ファイルのチェック
echo "Step 1: Checking environment configuration..."
if [ ! -f "$PROJECT_ROOT/config/.env" ]; then
    echo "Creating .env file from template..."
    cp "$PROJECT_ROOT/config/.env.example" "$PROJECT_ROOT/config/.env"
    echo ""
    echo "⚠️  Please edit config/.env and set your AWS credentials and Sysdig access key"
    echo ""
    echo "To get AWS credentials with Okta, run:"
    echo "  okta-aws-cli web --org-domain sysdig.okta.com \\"
    echo "    --oidc-client-id 0oaqz1xwwzHyCiV7A357 \\"
    echo "    --aws-acct-fed-app-id 0oaltf406vJIPOhrY356 \\"
    echo "    --profile draios-dev-developer \\"
    echo "    --write-aws-credentials"
    echo ""
    exit 1
else
    echo "✓ .env file found"
    source "$PROJECT_ROOT/config/.env"
fi

# 2. AWS認証情報の確認
echo ""
echo "Step 2: Verifying AWS credentials..."
if [ -z "$AWS_ACCESS_KEY_ID" ] || [ "$AWS_ACCESS_KEY_ID" = "your_access_key_here" ]; then
    echo "❌ AWS credentials not configured in .env"
    exit 1
fi
echo "✓ AWS credentials configured"

# 3. S3バケットの作成（存在しない場合）
echo ""
echo "Step 3: Checking S3 bucket..."
if aws s3 ls "s3://$S3_BUCKET_NAME" 2>/dev/null; then
    echo "✓ S3 bucket '$S3_BUCKET_NAME' already exists"
else
    echo "Creating S3 bucket '$S3_BUCKET_NAME'..."
    aws s3 mb "s3://$S3_BUCKET_NAME" --region "$AWS_REGION"
    echo "✓ S3 bucket created"
fi

# 4. Docker Composeの起動
echo ""
echo "Step 4: Starting Kafka infrastructure..."
cd "$PROJECT_ROOT"
docker-compose up -d

echo ""
echo "Waiting for services to be ready..."
sleep 10

# 5. Kafka Connectの準備待ち
echo ""
echo "Step 5: Waiting for Kafka Connect..."
max_attempts=30
attempt=0
while [ $attempt -lt $max_attempts ]; do
    if curl -s http://localhost:8083/ > /dev/null 2>&1; then
        echo "✓ Kafka Connect is ready"
        break
    fi
    attempt=$((attempt + 1))
    echo "Waiting... ($attempt/$max_attempts)"
    sleep 5
done

if [ $attempt -eq $max_attempts ]; then
    echo "❌ Kafka Connect failed to start"
    exit 1
fi

# 6. Kafka トピックの作成
echo ""
echo "Step 6: Creating Kafka topic..."
docker exec kafka kafka-topics --create \
    --bootstrap-server localhost:9092 \
    --topic sysdig-events \
    --partitions 3 \
    --replication-factor 1 \
    --if-not-exists \
    || echo "Topic already exists"

# 7. S3 Sink Connectorの登録
echo ""
echo "Step 7: Registering S3 Sink Connector..."

# 環境変数を置換したコネクタ設定を生成
cat "$PROJECT_ROOT/config/s3-sink-connector.json" | \
    sed "s/\${AWS_REGION}/$AWS_REGION/g" | \
    sed "s/\${S3_BUCKET_NAME}/$S3_BUCKET_NAME/g" > /tmp/s3-sink-connector-configured.json

# コネクタの登録
curl -X POST \
    -H "Content-Type: application/json" \
    --data @/tmp/s3-sink-connector-configured.json \
    http://localhost:8083/connectors

echo ""
echo ""
echo "=========================================="
echo "Setup completed successfully! ✓"
echo "=========================================="
echo ""
echo "Next steps:"
echo "1. Start Sysdig Agent:"
echo "   ./config/sysdig-agent-docker.sh"
echo ""
echo "2. Monitor Kafka topics:"
echo "   ./scripts/monitor-kafka.sh"
echo ""
echo "3. Check S3 data:"
echo "   ./scripts/check-s3-data.sh"
echo ""
echo "4. View Kafka UI:"
echo "   Open http://localhost:8080 in your browser"
echo ""
echo "5. Check connector status:"
echo "   ./scripts/check-connector-status.sh"
echo ""
