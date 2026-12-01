output "sms_notification_channel_name" {
  description = "Google Cloud Monitoring SMS notification channel name."
  value       = google_monitoring_notification_channel.cloud_function_errors.name
}