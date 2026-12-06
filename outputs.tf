output "zone_id" {
  description = "Cloudflare zone ID"
  value       = local.zone_id
}

output "zone_name" {
  description = "Zone name: from the zone lookup, or var.domain when zone_id_override is set"
  value       = var.zone_id_override == null ? data.cloudflare_zone.main[0].name : var.domain
}

output "nameservers" {
  description = "Cloudflare nameservers for the zone; null when zone_id_override is set (no lookup is made)"
  value       = var.zone_id_override == null ? data.cloudflare_zone.main[0].name_servers : null
}

output "dns_records_created" {
  description = "Map of record key to \"name (type)\" for every managed DNS record"
  value       = { for k, v in cloudflare_dns_record.this : k => "${v.name} (${v.type})" }
}

output "dnssec_status" {
  description = "DNSSEC status"
  value       = cloudflare_zone_dnssec.this.status
}

output "dnssec_ds_records" {
  description = "DS record for DNSSEC (add it at the domain registrar)"
  value       = cloudflare_zone_dnssec.this.ds
}

output "site_url" {
  description = "HTTPS URL of the apex domain"
  value       = "https://${var.domain}"
}

output "ruleset_ids" {
  description = "IDs of the managed rulesets (security_headers, cache, redirect); null for each feature that is off"
  value = {
    security_headers = one(cloudflare_ruleset.security_headers[*].id)
    cache            = one(cloudflare_ruleset.cache[*].id)
    redirect         = one(cloudflare_ruleset.redirect[*].id)
  }
}
