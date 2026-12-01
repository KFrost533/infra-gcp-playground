# GCP 検証案

下記、GCP 検証案の概要です。
それぞれterraformで実装していっています。

Gmailアドレスなどの機密情報は、GCPの機密情報保護情報をまとめる専用アカウントの Secret Manager に保存したシークレットを利用する構成です。

<img src="./img/gcp-secretmanager.png"></img>


# 検証案1: Cloud Storage → Cloud Run → Gmail

- Upload トリガー: CloudStorage へのファイルアップロード
- Delete トリガー: CloudStorage のファイル 削除
- 通知先: Gmailアドレス (別アカウントのSecret Manager に保存したものをTerraform内で活用)

```mermaid
flowchart LR
    User["ユーザー"] -->|"ファイルをアップロード"| Bucket["Cloud Storage<br/>&#123;project_id&#125;-event-notification"]

    Bucket -->|"object finalized"| UploadTrigger["Eventarc Trigger<br/>アップロード"]
    Bucket -->|"object deleted"| DeleteTrigger["Eventarc Trigger<br/>削除"]

    UploadTrigger --> UploadFunction["Cloud Functions 第2世代<br/>storage-upload-notifier-uploaded<br/>実行基盤: Cloud Run"]
    DeleteTrigger --> DeleteFunction["Cloud Functions 第2世代<br/>storage-upload-notifier-deleted<br/>実行基盤: Cloud Run"]

    Secrets["Secret Manager<br/>SMTP_CONFIG<br/>Gmailアドレス / アプリパスワード"] -. "実行時に取得" .-> UploadFunction
    Secrets -. "実行時に取得" .-> DeleteFunction
    
    MailAddress["Secret Manager<br/>mail_address"] -. "Terraformが通知先に設定" .-> UploadFunction
    MailAddress -. "Terraformが通知先に設定" .-> DeleteFunction

    UploadFunction -->|"Gmail SMTP<br/>smtp.gmail.com:587 / STARTTLS"| Gmail["Gmail"]
    DeleteFunction -->|"Gmail SMTP<br/>smtp.gmail.com:587 / STARTTLS"| Gmail

    Gmail --> UploadMail["アップロード通知<br/>件名 / バケット / オブジェクト / サイズ / gs:// URI"]
    Gmail --> DeleteMail["削除通知<br/>件名 / バケット / オブジェクト / gs:// URI"]

    EventarcSA["Service Account<br/>eventarc-storage-trigger"] -. "Eventarc呼び出し" .-> UploadTrigger
    EventarcSA -. "Eventarc呼び出し" .-> DeleteTrigger

    FunctionSA["Function Service Account"] -. "Secret Manager参照<br/>SMTP_CONFIG" .-> Secrets
    UploadFunction -. "実行ID" .-> FunctionSA
    DeleteFunction -. "実行ID" .-> FunctionSA
```

Cloud Functions 第2世代の実行基盤として Cloud Run を利用しています。  
アップロード時はオブジェクト名・容量・`gs://` URI、削除時はオブジェクト名と
`gs://` URIをメール本文に含めます。対象バケットのオブジェクトは30日後に削除され、
アップロードと削除の両イベントに対して通知が送信されます。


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


# 検証案2: Cloud Scheduler で定期実行 → Cloud Function で Youtube data 取得・CSV 出力 → Cloud Storage → BigQuery → グラフダウンロード 

```mermaid
flowchart LR
    Scheduler["Cloud Scheduler<br/>毎日 09:00 日本時間<br/>youtube-data-summary-daily"] -->|"OIDC認証付き POST<br/>&#123; source: cloud-storage &#125;"| Function["Cloud Functions 第2世代<br/>youtube_data_summary<br/>Python 3.12 / Cloud Run基盤"]

    Config["Cloud Storage<br/>config/youtube-search.json<br/>search_terms / result_limit"] -. "検索条件を取得" .-> Function
    Secret["Secret Manager<br/>youtube_api_key"] -. "YOUTUBE_API_KEY" .-> Function

    Function -->|"検索クエリ<br/>part=snippet / type=video"| YouTube["YouTube Data API v3"]
    YouTube -->|"動画データ<br/>最大50件 / 検索語"| Function

    Function -->|"CSVを生成<br/>検索語 / 順位 / 動画情報 / URL"| Output["Cloud Storage<br/>&#123;project_id&#125;-youtube-summary-storage<br/>youtube-search/YYYY/MM/DD/"]

    Function -. "Service Account<br/>Storage Object Creator / Viewer" .-> Output
    FunctionSA["Function Service Account"] -. "OIDC呼び出し権限<br/>roles/run.invoker" .-> Function

    Output -. "次段階<br/>未実装" .-> BigQuery["BigQuery"]
    BigQuery -. "次段階<br/>未実装" .-> Graph["グラフ生成・ダウンロード"]
```

CSVには `searched_at`、検索語、順位、動画ID、タイトル、説明、チャンネル、公開日時、サムネイルURL、動画URLが含まれます。


## Cloud Storage への CSV 出力

- Cloud Scheduler が毎日 09:00（日本時間）に HTTP Cloud Function を実行
- 登録した検索語ごとに YouTube Data API v3 で動画を最大 10 件検索
- 検索日時、動画 ID、タイトル、チャンネル、公開日時、URL などを 1 つの CSV にまとめる
- CSV を `{project_id}-youtube-summary-storage` バケットの `youtube-search/YYYY/MM/DD/` 配下へ保存
- BigQuery への取り込みとグラフ出力は次段階で追加予定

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

# 検証案3: CloudFunctionsなど各種ログデータ → Data Sink → Cloud Storage → BigQuery

目的: Data Sinkの利用に慣れる。