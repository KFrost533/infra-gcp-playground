resource "google_project_service" "general_logging_sink" {
  project = var.project_id
  service = "logging.googleapis.com"

  disable_on_destroy = false
}


# The SMS notification channel must be verified in Google Cloud Monitoring
# before it can receive alert notifications.
resource "google_logging_sink" "general_log_sink" {
  name        = "general-log-sink"
  project     = var.project_id
  destination = "storage.googleapis.com/${var.project_id}-general-log-storage"
  prefix     = "general-log/"

  filter = "resource.type=\"gcs_bucket\" AND logName=\"projects/${var.project_id}/logs/cloudaudit.googleapis.com%2Factivity\""

  depends_on = [google_project_service.general_logging_sink]
}

