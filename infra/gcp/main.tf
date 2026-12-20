terraform {
  required_version = ">= 1.10"

  required_providers {
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 7.0"
    }
  }
}

variable "billing_account" {
  type = string
}

locals {
  project_id = "expense-tracker-270178406997"
}

provider "google-beta" {
  project               = local.project_id
  user_project_override = true
}

provider "google-beta" {
  alias                 = "bootstrap"
  user_project_override = false
}

resource "google_project" "expense" {
  provider            = google-beta.bootstrap
  name                = "Cloud Expense Tracker"
  project_id          = local.project_id
  billing_account     = var.billing_account
  auto_create_network = false
  deletion_policy     = "DELETE"

  labels = {
    firebase = "enabled"
  }
}

resource "google_project_service" "services" {
  provider = google-beta.bootstrap
  project  = google_project.expense.project_id

  for_each = toset([
    "cloudbilling.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "firebase.googleapis.com",
    "firebasehosting.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com"
  ])

  service            = each.key
  disable_on_destroy = false
}

resource "google_firebase_project" "expense" {
  provider = google-beta
  project  = google_project.expense.project_id

  depends_on = [
    google_project_service.services
  ]
}

resource "google_firebase_hosting_site" "frontend" {
  provider = google-beta
  project  = google_firebase_project.expense.project
  site_id  = local.project_id

  deletion_policy = "ABANDON"
}

output "project_id" {
  value = google_project.expense.project_id
}

output "hosting_url" {
  value = google_firebase_hosting_site.frontend.default_url
}

output "project_number" {
  value = google_project.expense.number
}
