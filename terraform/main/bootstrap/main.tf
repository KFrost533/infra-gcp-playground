terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
}

provider "google" {
  project = var.gcp_secret_project_id
  region  = var.gcp_region

  default_labels = {
    environment = "playground"
    managed_by  = "terraform"
  }
}

# Secret Manager data sources
data "google_secret_manager_secret_version" "gcp_account_id" {
  project = var.gcp_secret_project_id
  secret  = "gcp_account_id"
}

data "google_secret_manager_secret_version" "gcp_account_name" {
  project = var.gcp_secret_project_id
  secret  = "gcp_account_name"
}

data "google_secret_manager_secret_version" "gcp_billing_account" {
  project = var.gcp_secret_project_id
  secret  = "gcp_billing_account"
}

data "google_secret_manager_secret_version" "mail_address" {
  project = var.gcp_secret_project_id
  secret  = "mail_address"
}

locals {
  gcp_account_name    = data.google_secret_manager_secret_version.gcp_account_name.secret_data
  gcp_account_id      = data.google_secret_manager_secret_version.gcp_account_id.secret_data
  gcp_billing_account = data.google_secret_manager_secret_version.gcp_billing_account.secret_data
}

module "cloudstorage_storage_notification" {
  source = "../module/cloudstorage/storageNotification"

  project_id                               = nonsensitive(local.gcp_account_id)
  project_name                             = nonsensitive(local.gcp_account_name)
  location                                 = var.gcp_region
  storage_notification_function_source_dir = "${path.module}/../module/cloudfunction/src/storage_notification"
}

module "cloudstorage_youtube" {
  source = "../module/cloudstorage/youtube"

  project_id                       = nonsensitive(local.gcp_account_id)
  project_name                     = nonsensitive(local.gcp_account_name)
  location                         = var.gcp_region
  function_source_bucket           = module.cloudstorage_storage_notification.function_source_bucket
  youtube_data_function_source_dir = "${path.module}/../module/cloudfunction/src/youtube_summary"
}

module "cloudstorage_general_log" {
  source = "../module/cloudstorage/generalLog"

  project_id   = nonsensitive(local.gcp_account_id)
  project_name = nonsensitive(local.gcp_account_name)
  location     = var.gcp_region
}

module "pubsub" {
  source = "../module/pubsub"

  project_id = nonsensitive(local.gcp_account_id)
}

module "iam" {
  source = "../module/iam"

  project_id = nonsensitive(local.gcp_account_id)
}

module "cloudfunction_storage_notification" {
  source = "../module/cloudfunction/storageNotification"

  project_id                                  = nonsensitive(local.gcp_account_id)
  secret_project_id                           = var.gcp_secret_project_id
  location                                    = var.gcp_region
  notification_email                          = nonsensitive(data.google_secret_manager_secret_version.mail_address.secret_data)
  bucket_name                                 = module.cloudstorage_storage_notification.bucket_name
  cloudfunction_source_bucket                 = module.cloudstorage_storage_notification.function_source_bucket
  storage_notification_function_source_object = module.cloudstorage_storage_notification.function_source_object
  eventarc_service_account_email              = module.iam.service_account_email

  depends_on = [module.pubsub, module.iam, module.eventarc]
}

module "cloudfunction_youtube" {
  source = "../module/cloudfunction/youtube"

  project_id                                  = nonsensitive(local.gcp_account_id)
  secret_project_id                           = var.gcp_secret_project_id
  location                                    = var.gcp_region
  cloudfunction_source_bucket                 = module.cloudstorage_storage_notification.function_source_bucket
  youtube_data_summary_function_source_object = module.cloudstorage_youtube.youtube_function_source_object
  youtube_output_bucket                       = module.cloudstorage_youtube.youtube_output_bucket
  youtube_config_object                       = module.cloudstorage_youtube.youtube_config_object

  depends_on = [module.iam]
}

module "cloudscheduler" {
  source = "../module/cloudscheduler"

  project_id            = nonsensitive(local.gcp_account_id)
  location              = var.gcp_region
  job_name              = "youtube-data-summary-daily"
  function_uri          = module.cloudfunction_youtube.youtube_function_uri
  service_account_email = module.cloudfunction_youtube.youtube_service_account_email
}

module "eventarc" {
  source = "../module/eventarc"

  project_id = nonsensitive(local.gcp_account_id)
}

module "cloudlogging_function" {
  source = "../module/cloudlogging/function"

  project_id        = nonsensitive(local.gcp_account_id)
  secret_project_id = var.gcp_secret_project_id
}

module "cloudlogging_sink" {
  source = "../module/cloudlogging/sink"

  project_id        = nonsensitive(local.gcp_account_id)
  secret_project_id = var.gcp_secret_project_id
}