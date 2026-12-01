resource "google_project_service" "services" {
  for_each = toset([
    "cloudbuild.googleapis.com",
    "cloudfunctions.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "youtube.googleapis.com"
  ])

  project = var.project_id
  service = each.value

  disable_on_destroy = false
}
resource "google_service_account" "function" {
  project      = var.project_id
  account_id   = var.service_account_id
  display_name = "Storage upload notification function"
}

resource "google_project_iam_member" "secret_accessor" {
  project = var.secret_project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.function.email}"
}

data "google_secret_manager_secret_version" "smtp_config" {
  project = var.secret_project_id
  secret  = var.smtp_secret_name
}

data "google_secret_manager_secret_version" "youtube_api_key" {
  project = var.secret_project_id
  secret  = var.youtube_api_key_secret_name
}

resource "google_storage_bucket_iam_member" "youtube_output_writer" {
  bucket = var.youtube_output_bucket
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.function.email}"
}

resource "google_storage_bucket_iam_member" "youtube_output_reader" {
  bucket = var.youtube_output_bucket
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.function.email}"
}

resource "google_project_iam_member" "scheduler_invoker" {
  project = var.project_id
  role    = "roles/run.invoker"
  member  = "serviceAccount:${google_service_account.function.email}"
}

locals {
  storage_notification_events = {
    uploaded = {
      event_type    = "google.cloud.storage.object.v1.finalized"
      function_name = "${var.storage_upload_notification_function_name}-uploaded"
    }
    deleted = {
      event_type    = "google.cloud.storage.object.v1.deleted"
      function_name = "${var.storage_upload_notification_function_name}-deleted"
    }
  }
}

resource "google_cloudfunctions2_function" "youtube_data_summary" {
  project  = var.project_id
  name     = var.youtube_data_function_name
  location = var.location

  build_config {
    runtime     = "python312"
    entry_point = "youtube_data_summary"

    source {
      storage_source {
        bucket = var.cloudfunction_source_bucket
        object = var.youtube_data_summary_function_source_object
      }
    }
  }

  service_config {
    available_memory      = "256M"
    timeout_seconds       = 60
    service_account_email = google_service_account.function.email

    environment_variables = {
      YOUTUBE_OUTPUT_BUCKET = var.youtube_output_bucket
      YOUTUBE_CONFIG_OBJECT = var.youtube_config_object
      YOUTUBE_RESULT_LIMIT  = tostring(var.youtube_result_limit)
      YOUTUBE_SEARCH_TERMS  = join(",", var.youtube_search_terms)
    }

    secret_environment_variables {
      key        = "YOUTUBE_API_KEY"
      project_id = var.secret_project_id
      secret     = var.youtube_api_key_secret_name
      version    = "latest"
    }
  }

  labels = {
    project = "youtube-data-summary"
  }

  depends_on = [
    google_project_service.services,
    google_project_iam_member.secret_accessor,
    google_storage_bucket_iam_member.youtube_output_writer,
    google_storage_bucket_iam_member.youtube_output_reader,
    google_project_iam_member.scheduler_invoker,
    data.google_secret_manager_secret_version.youtube_api_key
  ]
}
