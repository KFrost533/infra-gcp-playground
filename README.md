# GCP 検証案

下記、GCP 検証案の概要です。
それぞれterraformで実装していっています。

Gmailアドレスなどの機密情報は、GCPの機密情報保護情報をまとめる専用アカウントの Secret Manager に保存したシークレットを利用する構成です。

<img src="./img/gcp-secretmanager.png"></img>

<br />

# 検証案1: Cloud Storage → Cloud Run → Gmail

- Upload トリガー: CloudStorage へのファイルアップロード
- Delete トリガー: CloudStorage のファイル 削除
- 通知先: Gmailアドレス (別アカウントのSecret Manager に保存したものをTerraform内で活用)

```mermaid
flowchart LR
    PC["PC"] -->|"ファイルをアップロード / 削除"| Storage["Cloud Storage"]
    Storage -->|"Eventarc"| Function["Cloud Function<br/>第2世代 / Cloud Run"]
    Function -->|"成功<br/>Gmail SMTP"| Gmail["Gmail通知<br/>ファイル名・容量・gs:// URI"]

    Function -->|"ERRORログ"| Monitoring["Cloud Monitoring<br/>Alert Policy"]
    Monitoring -->|"通知"| SMS["SMS通知"]
```

<br />

# 実装結果

- 1: Cloud Storage へのファイルのアップロード結果
<br />

<img src="./img/plan1/GCP-event-notification-CloudStorage-Upload.png"></img>

- 2: Cloud Run実行ログ
<br />

<img src="./img/plan1/GCP-event-notification-CloudRun-log.png"></img>

- 3: Gmail通知内容
<br />

<img src="./img/plan1/GCP-event-notification-SentMail.png"></img>


## 改良案

- CloudFunctionが失敗した場合、Gmailで通知する機能追加済み。テスト中。

<br />

# 検証案2

Cloud Scheduler で定期実行 → Cloud Function で Youtube data 取得・CSV 出力 → Cloud Storage → BigQuery → グラフダウンロード

```mermaid
flowchart LR
    Scheduler["Cloud Scheduler<br/>毎日定期実行"] --> Function["Cloud Function<br/>YouTubeデータ取得"]
    Function -->|"検索"| YouTube["YouTube Data API"]
    YouTube -->|"動画データ"| Function
    Function -->|"CSV出力"| Storage["Cloud Storage"]

    Storage -. "次段階・未実装" .-> BigQuery["BigQuery"]
    BigQuery -. "次段階・未実装" .-> Graph["グラフ生成・ダウンロード"]
```

CSVには `searched_at`、検索語、順位、動画ID、タイトル、説明、チャンネル、公開日時、サムネイルURL、動画URLが含まれます。


## Cloud Storage への CSV 出力

検索条件は Cloud Storage の `config/youtube-search.json` で管理します。
初期内容は次のとおりです。


```json
{
  "search_terms": ["GCP Cloud Run"],
  "result_limit": 10
}
```

実行時刻は Cloud Scheduler モジュールの `schedule` と `timezone` で変更できます。

```sh
gcloud secrets create youtube_api_key \
  --project=parameter-store-505395
printf '%s' 'YOUR_YOUTUBE_DATA_API_KEY' | \
  gcloud secrets versions add youtube_api_key \
  --data-file=- \
  --project=parameter-store-505395
```

<br />

# 検証案3

目的: Data Sinkの利用に慣れる。

```mermaid
flowchart LR
    Logs["Cloud Functions / Cloud Storage<br/>各種ログ"] -->|"フィルター"| Sink["Cloud Logging<br/>Data Sink"]
    Sink -->|"ログをエクスポート"| Storage["Cloud Storage<br/>ログ保管"]
    Storage -. "次段階・未実装" .-> BigQuery["BigQuery"]
```

現時点では、Cloud Storage の Admin Activity 監査ログを Data Sink で
専用の Cloud Storage バケットへエクスポートしています。BigQuery への取り込みは
次段階です。