output "zone_id" {
  description = "Cloudflare zone ID"
  value       = module.cloudflare_github_pages.zone_id
}

output "nameservers" {
  description = "Cloudflare nameservers for the zone"
  value       = module.cloudflare_github_pages.nameservers
}

output "dns_records_created" {
  description = "Map of record key to \"name (type)\" for every managed DNS record"
  value       = module.cloudflare_github_pages.dns_records_created
}

output "dnssec_ds_records" {
  description = "DS record for DNSSEC (add it at the domain registrar)"
  value       = module.cloudflare_github_pages.dnssec_ds_records
}
