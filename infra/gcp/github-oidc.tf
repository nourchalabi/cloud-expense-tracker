resource "google_service_account" "github_deployer" {
  provider     = google-beta
  project      = local.project_id
  account_id   = "github-firebase-deployer"
  display_name = "GitHub Actions Firebase Deployer"
}

resource "google_project_iam_member" "github_hosting" {
  provider = google-beta
  project  = local.project_id
  role     = "roles/firebasehosting.admin"
  member   = "serviceAccount:${google_service_account.github_deployer.email}"
}

resource "google_project_iam_member" "github_api_viewer" {
  provider = google-beta
  project  = local.project_id
  role     = "roles/serviceusage.apiKeysViewer"
  member   = "serviceAccount:${google_service_account.github_deployer.email}"
}

resource "google_iam_workload_identity_pool" "github" {
  provider                  = google-beta
  project                   = local.project_id
  workload_identity_pool_id = "github-expense-pool"
  display_name              = "GitHub Expense Tracker"

  depends_on = [google_project_service.services]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  provider = google-beta
  project  = local.project_id

  workload_identity_pool_id = google_iam_workload_identity_pool.github.workload_identity_pool_id

  workload_identity_pool_provider_id = "github-provider"
  display_name                       = "GitHub Actions OIDC"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  attribute_condition = "assertion.repository == 'nourchalabi/cloud-expense-tracker' && assertion.ref == 'refs/heads/main' && assertion.event_name == 'push'"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "github_identity" {
  provider = google-beta

  service_account_id = google_service_account.github_deployer.name

  role = "roles/iam.workloadIdentityUser"

  member = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/nourchalabi/cloud-expense-tracker"
}

output "github_identity_provider" {
  value = google_iam_workload_identity_pool_provider.github.name
}

output "github_deployer_email" {
  value = google_service_account.github_deployer.email
}