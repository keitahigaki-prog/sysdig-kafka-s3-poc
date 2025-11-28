# Sysdig Agent -> Kafka -> S3 検証環境

Sysdig Agent の Local Forwarding 機能を使用して、イベントデータを Kafka 経由で AWS S3 にアーカイブする検証環境です。

## アーキテクチャ

```
Sysdig Agent (Local Forwarding)
    ↓ (Kafka Producer)
Kafka Broker
    ↓ (Kafka Connect)
S3 Bucket
```

## コンポーネント

- **Sysdig Agent**: イベントデータの収集と Kafka への転送
- **Apache Kafka**: メッセージブローカー (Confluent Platform)
- **Zookeeper**: Kafka のメタデータ管理
- **Kafka Connect**: Kafka から S3 へのデータ転送
- **Kafka UI**: Kafka の監視用 Web UI
- **AWS S3**: データのアーカイブ先

## 前提条件

### 必須ツール

- Docker Desktop (または Docker Engine + Docker Compose)
- AWS CLI v2
- jq (JSONパーサー)
- okta-aws-cli (AWS認証情報取得用)

### AWS 認証情報

Okta経由でAWS認証情報を取得:

```bash
okta-aws-cli web \
  --org-domain sysdig.okta.com \
  --oidc-client-id 0oaqz1xwwzHyCiV7A357 \
  --aws-acct-fed-app-id 0oaltf406vJIPOhrY356 \
  --profile draios-dev-developer \
  --write-aws-credentials
```

その後、環境変数をエクスポート:

```bash
export AWS_ACCESS_KEY_ID=$(aws configure get aws_access_key_id --profile draios-dev-developer)
export AWS_SECRET_ACCESS_KEY=$(aws configure get aws_secret_access_key --profile draios-dev-developer)
export AWS_SESSION_TOKEN=$(aws configure get aws_session_token --profile draios-dev-developer)
export AWS_DEFAULT_REGION=us-east-1
```

## セットアップ手順

### 1. 環境設定

```bash
cd sysdig-kafka-s3-poc
cp config/.env.example config/.env
```

`.env` ファイルを編集して以下を設定:

- AWS認証情報 (上記で取得したもの)
- S3バケット名
- Sysdig Access Key
- Sysdig Collector情報

### 2. 検証環境の起動

```bash
./scripts/setup.sh
```

このスクリプトは以下を自動実行します:

1. 環境変数の検証
2. S3バケットの作成 (存在しない場合)
3. Kafka インフラの起動 (Docker Compose)
4. Kafka トピックの作成
5. S3 Sink Connector の登録

### 3. Sysdig Agent の起動

```bash
./config/sysdig-agent-docker.sh
```

### 4. 動作確認

#### テストイベントの送信

```bash
./scripts/send-test-event.sh
```

#### Kafka メッセージの確認

```bash
./scripts/monitor-kafka.sh
```

#### S3 データの確認

```bash
./scripts/check-s3-data.sh
```

#### Kafka Connect ステータスの確認

```bash
./scripts/check-connector-status.sh
```

## 監視とトラブルシューティング

### Kafka UI

ブラウザで以下を開く:

```
http://localhost:8080
```

トピック、メッセージ、コネクタの状態を GUI で確認できます。

### ログの確認

```bash
# Kafka ログ
docker logs -f kafka

# Kafka Connect ログ
docker logs -f kafka-connect

# Sysdig Agent ログ
docker logs -f sysdig-agent
```

### コネクタの再起動

```bash
curl -X POST http://localhost:8083/connectors/sysdig-s3-sink/restart
```

### トピックのメッセージ数確認

```bash
docker exec kafka kafka-run-class kafka.tools.GetOffsetShell \
  --broker-list localhost:9092 \
  --topic sysdig-events
```

## S3 データ構造

S3 には以下の形式でデータが保存されます:

```
s3://your-bucket-name/
└── sysdig-data/
    └── sysdig-events/
        └── year=2024/
            └── month=11/
                └── day=28/
                    └── hour=10/
                        ├── sysdig-events+0+0000000000.json
                        ├── sysdig-events+1+0000000000.json
                        └── sysdig-events+2+0000000000.json
```

- パーティション毎にファイルが作成されます
- タイムベースのパーティショニング (年/月/日/時)
- JSON形式でデータが保存されます

## S3 Sink Connector 設定

詳細な設定は `config/s3-sink-connector.json` を参照してください。

主要な設定:

- **flush.size**: 100メッセージ毎にS3に書き込み
- **rotate.schedule.interval.ms**: 60秒毎にファイルローテーション
- **partition.duration.ms**: 1時間毎のパーティション
- **format.class**: JSON形式

## パフォーマンスチューニング

### Kafka Producer (Sysdig Agent側)

`config/dragent.yaml` の `producer_config` セクション:

- `batch.size`: バッチサイズ (デフォルト: 16384)
- `linger.ms`: バッチ待機時間 (デフォルト: 10ms)
- `compression.type`: 圧縮方式 (snappy)

### Kafka Connect (S3 Sink)

`config/s3-sink-connector.json`:

- `flush.size`: フラッシュサイズ
- `s3.part.size`: マルチパートアップロードのパートサイズ

## クリーンアップ

検証環境を停止・削除:

```bash
./scripts/cleanup.sh
```

S3のデータも削除する場合:

```bash
# S3バケット名を環境変数から取得
source config/.env

# データを削除
aws s3 rm s3://$S3_BUCKET_NAME --recursive

# バケットを削除
aws s3 rb s3://$S3_BUCKET_NAME
```

## トラブルシューティング

### Kafka Connect が S3 にデータを送信しない

1. コネクタのステータスを確認:
   ```bash
   ./scripts/check-connector-status.sh
   ```

2. AWS認証情報を確認:
   ```bash
   docker exec kafka-connect env | grep AWS
   ```

3. コネクタを再起動:
   ```bash
   curl -X POST http://localhost:8083/connectors/sysdig-s3-sink/restart
   ```

### Sysdig Agent が Kafka に接続できない

1. Kafka が起動しているか確認:
   ```bash
   docker ps | grep kafka
   ```

2. Sysdig Agent のログを確認:
   ```bash
   docker logs sysdig-agent | grep -i kafka
   ```

3. ネットワーク接続を確認:
   ```bash
   docker exec sysdig-agent nc -zv localhost 9093
   ```

### S3 アクセス権限エラー

AWS認証情報のセッショントークンが期限切れの可能性があります。
Okta経由で再度認証情報を取得してください。

## 参考資料

- [Sysdig Agent Local Forwarding](https://docs.sysdig.com/en/docs/sysdig-secure/integrations-for-sysdig-secure/data-forwarding/)
- [Confluent S3 Sink Connector](https://docs.confluent.io/kafka-connectors/s3-sink/current/overview.html)
- [Apache Kafka Documentation](https://kafka.apache.org/documentation/)

## ライセンス

This is a Proof of Concept (PoC) project for internal validation purposes.
