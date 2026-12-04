variable "project_id" {
  description = "The GCP project ID."
  type        = string
  default     = "event-driven-notification"
}

variable "gcp_secret_project_id" {
  description = "Existing GCP project ID containing the Secret Manager values."
  type        = string
  default     = "parameter-store-505395"
}

variable "gcp_region" {
  description = "The GCP region."
  default     = "australia-southeast1" # Sydney region
  type        = string
}