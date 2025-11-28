#!/bin/bash

# S3 バケットにアップロードされたデータを確認

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# 環境変数の読み込み
if [ -f "$PROJECT_ROOT/config/.env" ]; then
    source "$PROJECT_ROOT/config/.env"
else
    echo "Error: .env file not found"
    exit 1
fi

echo "=========================================="
echo "S3 Bucket Contents"
echo "Bucket: $S3_BUCKET_NAME"
echo "=========================================="
echo ""

# バケット内のファイル一覧を表示
echo "Files in S3:"
aws s3 ls "s3://$S3_BUCKET_NAME/" --recursive --human-readable --summarize

echo ""
echo "=========================================="
echo "Recent files (last 10):"
echo "=========================================="
aws s3 ls "s3://$S3_BUCKET_NAME/" --recursive | tail -n 10

echo ""
echo "To download a specific file, run:"
echo "  aws s3 cp s3://$S3_BUCKET_NAME/path/to/file local-file.json"
echo ""
echo "To view the content of a file directly:"
echo "  aws s3 cp s3://$S3_BUCKET_NAME/path/to/file - | jq ."
