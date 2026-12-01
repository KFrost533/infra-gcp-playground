variable "project_id" {
  description = "GCP project ID where Cloud Logging monitoring is configured."
  type        = string
}

variable "secret_project_id" {
  description = "GCP project ID containing the SMS notification phone number."
  type        = string
}

variable "sms_number_secret_name" {
  description = "Secret Manager secret containing the SMS number in E.164 format."
  type        = string
  default     = "monitoring_sms_number"
}

variable "sms_channel_display_name" {
  description = "Display name for the Google Cloud SMS notification channel."
  type        = string
  default     = "Cloud Function errors SMS"
}

variable "function_names" {
  description = "Map of logical names to deployed Cloud Function names."
  type        = map(string)
  default = {
    storage_uploaded = "storage-upload-notifier-uploaded"
    storage_deleted  = "storage-upload-notifier-deleted"
    youtube          = "youtube-data-summary"
  }
}
