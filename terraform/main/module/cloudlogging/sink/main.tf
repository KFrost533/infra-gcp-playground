resource "google_project_service" "general_logging_sink" {
  project = var.project_id
  service = "logging.googleapis.com"

  disable_on_destroy = false
}

# name: the name of logging sink
# prefix: the prefix of the cloud storage
# filter: the filter expression for the logging data
locals {
  log_sinks = {
    gcs_audit = {
      name   = "general-log-sink"
      prefix = "gcs-audit"
      filter = "resource.type=\"gcs_bucket\" AND logName=\"projects/${var.project_id}/logs/cloudaudit.googleapis.com%2Factivity\""
    }
    cloud_function = {
      name   = "cloud-function-log-sink"
      prefix = "cloud-function"
      filter = <<-EOT
        resource.type = "cloud_function"
        OR resource.type = "cloud_run_revision"
      EOT
    }
    cloud_scheduler = {
      name   = "cloud-scheduler-log-sink"
      prefix = "cloud-scheduler"
      filter = "resource.type=\"cloud_scheduler_job\""
    }
  }
}

resource "google_logging_sink" "general_log_sink" {
  for_each = local.log_sinks

  name        = each.value.name
  project     = var.project_id
  destination = "storage.googleapis.com/${var.project_id}-general-log-storage"
  prefix      = each.value.prefix
  filter      = each.value.filter

  depends_on = [google_project_service.general_logging_sink]
}

resource "google_storage_bucket_iam_member" "log_sink_writer" {
  for_each = google_logging_sink.general_log_sink

  bucket = "${var.project_id}-general-log-storage"
  role   = "roles/storage.objectCreator"
  member = each.value.writer_identity
}
