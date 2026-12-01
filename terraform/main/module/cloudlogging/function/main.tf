resource "google_project_service" "logging" {
  project = var.project_id
  service = "logging.googleapis.com"

  disable_on_destroy = false
}

resource "google_project_service" "monitoring" {
  project = var.project_id
  service = "monitoring.googleapis.com"

  disable_on_destroy = false
}

data "google_secret_manager_secret_version" "sms_number" {
  project = var.secret_project_id
  secret  = var.sms_number_secret_name
}

resource "google_logging_metric" "cloud_function_errors" {
  for_each = var.function_names

  project     = var.project_id
  name        = "cloud-function-errors-${replace(each.key, "_", "-")}"
  description = "ERROR log count for Cloud Function ${each.value}"
  filter      = <<-EOT
    severity="ERROR"
    AND (
      (resource.type="cloud_function" AND resource.labels.function_name="${each.value}")
      OR
      (resource.type="cloud_run_revision" AND resource.labels.service_name="${each.value}")
    )
  EOT

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }

  depends_on = [google_project_service.logging]
}

# The SMS notification channel must be verified in Google Cloud Monitoring
# before it can receive alert notifications.
resource "google_monitoring_notification_channel" "cloud_function_errors" {
  project      = var.project_id
  display_name = var.sms_channel_display_name
  type         = "sms"

  labels = {
    number = nonsensitive(data.google_secret_manager_secret_version.sms_number.secret_data)
  }

  depends_on = [google_project_service.monitoring]
}

resource "google_monitoring_alert_policy" "cloud_function_errors" {
  for_each = var.function_names

  project      = var.project_id
  display_name = "Cloud Function ERROR: ${each.value}"
  combiner     = "OR"

  conditions {
    display_name = "At least one ERROR log"

    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/cloud-function-errors-${replace(each.key, "_", "-")}\" AND resource.type=\"global\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_DELTA"
      }
    }
  }

  notification_channels = [
    google_monitoring_notification_channel.cloud_function_errors.name
  ]

  alert_strategy {
    auto_close = "86400s"
  }

  depends_on = [
    google_logging_metric.cloud_function_errors,
    google_monitoring_notification_channel.cloud_function_errors
  ]
}