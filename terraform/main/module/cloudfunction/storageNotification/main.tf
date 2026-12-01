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

resource "google_cloudfunctions2_function" "storage_notification" {
  for_each = local.storage_notification_events

  project  = var.project_id
  name     = each.value.function_name
  location = var.location

  build_config {
    runtime     = "python312"
    entry_point = "storage_changed"

    source {
      storage_source {
        bucket = var.cloudfunction_source_bucket
        object = var.storage_notification_function_source_object
      }
    }
  }

  service_config {
    available_memory      = "256M"
    timeout_seconds       = 60
    service_account_email = google_service_account.function.email

    environment_variables = {
      NOTIFICATION_TO = var.notification_email
    }

    secret_environment_variables {
      key        = "SMTP_CONFIG"
      project_id = var.secret_project_id
      secret     = var.smtp_secret_name
      version    = "latest"
    }
  }

  event_trigger {
    trigger_region        = var.location
    event_type            = each.value.event_type
    retry_policy          = "RETRY_POLICY_RETRY"
    service_account_email = var.eventarc_service_account_email

    event_filters {
      attribute = "bucket"
      value     = var.bucket_name
    }
  }

  labels = {
    project    = "storage-change-notifier"
    event_type = each.key
  }

  depends_on = [
    google_project_service.services,
    google_project_iam_member.secret_accessor,
    data.google_secret_manager_secret_version.smtp_config
  ]
}
