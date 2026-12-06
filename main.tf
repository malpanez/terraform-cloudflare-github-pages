data "cloudflare_zone" "main" {
  count = var.zone_id_override == null ? 1 : 0

  filter = {
    name   = var.domain
    status = "active"
  }
}

locals {
  zone_id = (
    var.zone_id_override != null ?
    var.zone_id_override :
    coalesce(data.cloudflare_zone.main[0].zone_id, data.cloudflare_zone.main[0].id)
  )

  default_zone_settings = {
    always_use_https         = "on"
    automatic_https_rewrites = "on"
    min_tls_version          = "1.2"
    tls_1_3                  = "on"
    browser_check            = "on"
    brotli                   = "on"
    http3                    = "on"
    zero_rtt                 = "on"
    early_hints              = "on"
    rocket_loader            = "off"
    ssl                      = "full"
  }

  user_zone_settings = var.zone_settings == null ? tomap({}) : tomap({
    for setting, value in var.zone_settings :
    setting => value
    if setting != "security_header" && value != null
  })

  record_name_normalised = {
    for key, record in var.dns_records :
    key => lower(trimsuffix(record.name == null ? "" : record.name, "."))
  }

  record_fqdn = {
    for key, name in local.record_name_normalised :
    key => (
      name == "" || name == "@" || name == var.domain ? var.domain :
      trimsuffix(name, ".${var.domain}") != name ? name :
      "${name}.${var.domain}"
    )
  }

  merged_zone_settings = merge(local.default_zone_settings, local.user_zone_settings)

  zone_setting_targets = {
    for setting, value in local.merged_zone_settings :
    setting => {
      setting_id = setting == "zero_rtt" ? "0rtt" : setting
      value      = value
    }
    if value != null
  }

  security_header = try(var.zone_settings.security_header, null)

  security_header_payload = local.security_header == null ? null : {
    strict_transport_security = {
      enabled            = local.security_header.enabled
      max_age            = local.security_header.max_age
      include_subdomains = local.security_header.include_subdomains
      preload            = local.security_header.preload
      nosniff            = local.security_header.nosniff
    }
  }
}

resource "cloudflare_dns_record" "this" {
  for_each = var.dns_records

  zone_id = local.zone_id
  # The API stores the FQDN; a relative name would show as a change on every refresh.
  name    = local.record_fqdn[each.key]
  type    = upper(each.value.type)
  content = each.value.content
  data    = each.value.data
  proxied = each.value.proxied
  ttl     = each.value.ttl
  comment = each.value.comment

  # SRV carries its priority inside data; the provider's own SRV acceptance test sets both.
  priority = upper(each.value.type) == "SRV" ? try(each.value.data.priority, null) : each.value.priority
}

resource "cloudflare_zone_setting" "zone_settings" {
  for_each = local.zone_setting_targets

  zone_id    = local.zone_id
  setting_id = each.value.setting_id
  value      = each.value.value
}

resource "cloudflare_zone_setting" "security_header" {
  count = local.security_header_payload == null ? 0 : 1

  zone_id    = local.zone_id
  setting_id = "security_header"
  value      = local.security_header_payload
}

resource "cloudflare_zone_dnssec" "this" {
  zone_id = local.zone_id
  status  = "active"
}
