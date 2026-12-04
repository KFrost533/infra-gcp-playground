output "youtube_function_source_object" {
  description = "Object containing the YouTube Cloud Function source archive."
  value       = google_storage_bucket_object.youtube_data.name
}

output "youtube_output_bucket" {
  description = "Bucket containing exported YouTube search CSV files."
  value       = google_storage_bucket.youtube_summary_data_storage.name
}

output "youtube_config_object" {
  description = "Object containing the editable YouTube search configuration."
  value       = google_storage_bucket_object.youtube_search_config.name
}