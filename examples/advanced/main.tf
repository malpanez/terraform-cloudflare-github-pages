terraform {
  required_version = ">= 1.9.0"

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

  security_headers   = {}
  canonical_redirect = "www_to_apex"
  cache_rules = {
    bypass_paths = ["/sw.js"]
  }
}
