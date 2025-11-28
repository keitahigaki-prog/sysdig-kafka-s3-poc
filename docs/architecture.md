# アーキテクチャ詳細

## システム構成図

```
┌─────────────────────────────────────────────────────────────────┐
│                        Host Machine (Mac)                        │
│                                                                   │
│  ┌──────────────────┐                                            │
│  │  Sysdig Agent    │                                            │
│  │  (Docker)        │                                            │
│  │                  │                                            │
│  │  - Event         │                                            │
│  │    Collection    │                                            │
│  │  - Local         │                                            │
│  │    Forwarding    │                                            │
│  └────────┬─────────┘                                            │
│           │ Kafka Producer                                       │
│           │ (localhost:9093)                                     │
│           ↓                                                      │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │            Kafka Infrastructure (Docker Compose)          │   │
│  │                                                            │   │
│  │  ┌─────────────┐      ┌──────────────┐                  │   │
│  │  │  Zookeeper  │◄─────│    Kafka     │                  │   │
│  │  │   :2181     │      │  Broker      │                  │   │
│  │  └─────────────┘      │   :9092      │                  │   │
│  │                       │   :9093      │                  │   │
│  │                       └──────┬───────┘                  │   │
│  │                              │                           │   │
│  │                              │ Topics:                   │   │
│  │                              │ - sysdig-events          │   │
│  │                              │                           │   │
│  │                              ↓                           │   │
│  │                       ┌──────────────┐                  │   │
│  │                       │    Kafka     │                  │   │
│  │                       │   Connect    │                  │   │
│  │                       │    :8083     │                  │   │
│  │                       │              │                  │   │
│  │                       │  S3 Sink     │                  │   │
│  │                       │  Connector   │                  │   │
│  │                       └──────┬───────┘                  │   │
│  │                              │ AWS SDK                   │   │
│  └──────────────────────────────┼──────────────────────────┘   │
│                                 │                               │
│  ┌─────────────┐                │                               │
│  │  Kafka UI   │                │                               │
│  │   :8080     │                │                               │
│  └─────────────┘                │                               │
└─────────────────────────────────┼───────────────────────────────┘
                                  │
                                  │ HTTPS
                                  ↓
                          ┌───────────────┐
                          │   AWS S3      │
                          │               │
                          │  your-bucket/ │
                          │   sysdig-data/│
                          └───────────────┘
```

## データフロー

### 1. イベント収集 (Sysdig Agent)

```
System Events
    ↓
Sysdig Agent Kernel Module
    ↓
Agent Processing
    ↓
Local Forwarder (Kafka Producer)
```

### 2. Kafka への転送

```
Sysdig Agent
    → Kafka Producer Client
    → TCP Connection (localhost:9093)
    → Kafka Broker
    → Topic: sysdig-events (3 partitions)
```

### 3. S3 への保存

```
Kafka Topic (sysdig-events)
    → Kafka Connect Consumer
    → S3 Sink Connector
    → Buffering (100 messages or 60 seconds)
    → S3 Multipart Upload
    → S3 Object (JSON format)
```

## コンポーネント詳細

### Sysdig Agent

**役割**: システムイベントの収集と Kafka への転送

**設定ファイル**: `config/dragent.yaml`

**主要機能**:
- カーネルモジュールによるシステムコール監視
- コンテナ・プロセスのメタデータ収集
- Local Forwarding (Kafka Producer)
- Sysdig Backend への通常の送信 (並行動作)

**パフォーマンス設定**:
- Compression: Snappy
- Batch Size: 16384 bytes
- Linger Time: 10ms
- In-flight Requests: 5

### Apache Kafka

**役割**: メッセージキューイング

**Version**: Confluent Platform 7.5.0

**トピック構成**:
- Name: `sysdig-events`
- Partitions: 3
- Replication Factor: 1 (開発環境)
- Retention: 168 hours (7 days)

**リスナー構成**:
- `PLAINTEXT://kafka:9092` - コンテナ間通信
- `PLAINTEXT_HOST://localhost:9093` - ホストからの接続

### Kafka Connect

**役割**: Kafka から S3 へのデータパイプライン

**Version**: Confluent Platform 7.5.0

**コネクタ**: S3 Sink Connector (Confluent)

**主要設定**:
- Flush Size: 100 messages
- Rotation Interval: 60 seconds
- Partition Duration: 1 hour
- Format: JSON
- Compression: None (S3側で設定可能)

**パーティショニング**:
- Time-based partitioning
- Pattern: `year=YYYY/month=MM/day=dd/hour=HH`

### S3 Storage

**データ構造**:

```
s3://bucket-name/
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

**ファイル命名規則**:
- Format: `{topic}+{partition}+{start_offset}.json`
- Example: `sysdig-events+0+0000000000.json`

**ファイルサイズ**:
- S3 Part Size: 5MB (設定値)
- 実際のサイズ: flush.size と rotate.schedule により決定

## ネットワーク構成

### Docker Network

**Network Name**: `sysdig-kafka-net`

**Network Type**: Bridge

**接続コンポーネント**:
- Zookeeper
- Kafka Broker
- Kafka Connect
- Kafka UI

### ポートマッピング

| コンポーネント | コンテナポート | ホストポート | プロトコル | 用途 |
|--------------|--------------|------------|----------|------|
| Zookeeper | 2181 | 2181 | TCP | Kafka管理 |
| Kafka | 9092 | - | TCP | コンテナ間通信 |
| Kafka | 9093 | 9093 | TCP | ホスト接続 |
| Kafka Connect | 8083 | 8083 | HTTP | REST API |
| Kafka UI | 8080 | 8080 | HTTP | Web UI |

## セキュリティ

### 認証・認可

**Kafka**:
- 現在: 認証なし (PLAINTEXT)
- 本番環境: SASL/SSL の使用を推奨

**S3**:
- AWS IAM認証 (Access Key + Secret Key + Session Token)
- Okta経由で一時認証情報を取得

### データ暗号化

**転送中**:
- Sysdig Agent → Kafka: 暗号化なし (localhost)
- Kafka → S3: HTTPS (TLS 1.2+)

**保存時**:
- Kafka: 暗号化なし (オプションで設定可能)
- S3: Server-Side Encryption (SSE-S3) 推奨

## スケーラビリティ

### 現在の構成 (PoC)

- Kafka Broker: 1台
- Partitions: 3
- Kafka Connect Tasks: 1

### 本番環境での推奨構成

**Kafka クラスタ**:
- Brokers: 3台以上
- Replication Factor: 3
- Min In-Sync Replicas: 2

**Kafka Connect**:
- Distributed Mode
- Tasks: パーティション数と同じ (3)
- Worker Nodes: 2台以上

**パーティション設計**:
- 予想スループットに基づいて決定
- 1パーティション ≈ 1-10MB/sec
- Consumer並列度 = パーティション数

## モニタリング指標

### Kafka メトリクス

- MessagesInPerSec
- BytesInPerSec
- BytesOutPerSec
- UnderReplicatedPartitions
- OfflinePartitionsCount

### Kafka Connect メトリクス

- connector-total-task-count
- connector-running-task-count
- connector-failed-task-count
- sink-record-send-rate
- sink-record-send-total

### S3 メトリクス

- PutRequests
- TotalRequestLatency
- 4xxErrors / 5xxErrors

## パフォーマンスチューニング

### スループット向上

1. **Kafka Producer (Sysdig Agent)**
   ```yaml
   batch.size: 32768          # デフォルト: 16384
   linger.ms: 20              # デフォルト: 10
   compression.type: lz4      # デフォルト: snappy
   buffer.memory: 67108864    # デフォルト: 33554432
   ```

2. **Kafka Broker**
   ```yaml
   num.network.threads: 8
   num.io.threads: 8
   socket.send.buffer.bytes: 102400
   socket.receive.buffer.bytes: 102400
   ```

3. **S3 Sink Connector**
   ```json
   {
     "flush.size": "1000",
     "s3.part.size": "10485760",
     "tasks.max": "3"
   }
   ```

### レイテンシ削減

1. **Kafka Producer**
   ```yaml
   linger.ms: 0
   acks: 1
   ```

2. **S3 Sink Connector**
   ```json
   {
     "flush.size": "10",
     "rotate.schedule.interval.ms": "10000"
   }
   ```

## コスト最適化

### S3 コスト

**ストレージクラス**:
- Standard: 頻繁にアクセスするデータ
- Standard-IA: 30日以上古いデータ
- Glacier: 長期アーカイブ (90日以上)

**ライフサイクルポリシー例**:
```json
{
  "Rules": [
    {
      "Id": "TransitionToIA",
      "Status": "Enabled",
      "Transitions": [
        {
          "Days": 30,
          "StorageClass": "STANDARD_IA"
        },
        {
          "Days": 90,
          "StorageClass": "GLACIER"
        }
      ]
    }
  ]
}
```

### ファイルサイズ最適化

- 推奨ファイルサイズ: 100MB - 1GB
- 小さすぎるファイル → S3 リクエストコスト増加
- 大きすぎるファイル → クエリパフォーマンス低下

**最適化のためのチューニング**:
```json
{
  "flush.size": "10000",
  "rotate.schedule.interval.ms": "300000",
  "s3.part.size": "52428800"
}
```

## ディザスタリカバリ

### バックアップ戦略

1. **Kafka データ**
   - S3 へのレプリケーション (Kafka Connect経由)
   - 保持期間: 7日間

2. **S3 データ**
   - S3 Versioning 有効化
   - Cross-Region Replication (オプション)

### 復旧手順

**Kafka障害時**:
1. Kafka Brokerを再起動
2. Offset情報は Zookeeper/Kafka内部トピックに保存
3. Kafka Connect が自動的に再開

**S3障害時**:
- S3は99.999999999% (11 9's) の耐久性
- Cross-Region Replication で冗長化

## 今後の拡張

### 考えられる機能追加

1. **データ変換**
   - Kafka Streams でのリアルタイム処理
   - データエンリッチメント
   - フィルタリング

2. **複数送信先**
   - Elasticsearch
   - データウェアハウス (Snowflake, BigQuery)
   - データレイク (Delta Lake)

3. **セキュリティ強化**
   - Kafka: SASL/SSL
   - S3: KMS暗号化
   - Network: VPC Endpoints

4. **監視強化**
   - Prometheus + Grafana
   - CloudWatch統合
   - アラート設定
