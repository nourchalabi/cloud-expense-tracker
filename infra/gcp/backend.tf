terraform {
  backend "s3" {
    bucket       = "expense-tracker-tfstate-270178406997"
    key          = "gcp/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
