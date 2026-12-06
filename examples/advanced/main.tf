terraform {
  required_version = ">= 1.3.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.29"
    }
  }
}

provider "cloudflare" {}

module "cloudflare_github_pages" {
  source = "../.."

  domain        = var.domain
  dns_records   = var.dns_records
  zone_settings = var.zone_settings
}
