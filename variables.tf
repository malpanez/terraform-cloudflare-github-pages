variable "domain" {
  description = "Apex domain of the Cloudflare zone, lowercase (e.g. example.com; internationalised names in punycode, xn--...). Also the default record name."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9-]+\\.)+([a-z]{2,}|xn--[a-z0-9-]+)$", var.domain))
    error_message = "domain must be a lowercase hostname such as example.com (use punycode, xn--..., for internationalised names)."
  }
}

variable "dns_records" {
  description = <<-EOT
    DNS records to manage, keyed by a stable identifier. CAA and SRV records take `data`
    (CAA: flags, tag, value; SRV: priority, weight, port, target) and no `content`; every
    other type takes `content` and no `data`. `name` defaults to the apex domain; it may be
    relative (`www`), `@`, or a full name; case and a trailing dot are ignored. `type` is
    case-insensitive and sent in upper case. `ttl` is 1 (automatic) or 60-86400, and 1 is
    required for proxied records.
  EOT
  type = map(object({
    name    = optional(string)
    type    = string
    content = optional(string)
    data = optional(object({
      flags    = optional(number)
      tag      = optional(string)
      value    = optional(string)
      priority = optional(number)
      weight   = optional(number)
      port     = optional(number)
      target   = optional(string)
    }))
    proxied  = optional(bool, false)
    ttl      = optional(number, 1)
    priority = optional(number)
    comment  = optional(string)
  }))
  nullable = false

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      contains(["A", "AAAA", "CNAME", "MX", "TXT", "CAA", "NS", "SRV"], upper(record.type))
    ])
    error_message = "Each DNS record type must be one of: A, AAAA, CNAME, MX, TXT, CAA, NS, SRV."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      contains(["CAA", "SRV"], upper(record.type)) ?
      (record.data != null && record.content == null) :
      (record.content != null && record.data == null)
    ])
    error_message = "CAA and SRV records require data and no content; every other record type requires content and no data."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      floor(record.ttl) == record.ttl && (record.ttl == 1 || (record.ttl >= 60 && record.ttl <= 86400))
    ])
    error_message = "Each DNS record ttl must be 1 (automatic) or a whole number between 60 and 86400."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      !record.proxied || record.ttl == 1
    ])
    error_message = "Proxied DNS records must use ttl = 1 (automatic)."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      upper(record.type) != "SRV" || record.data == null || try(
        floor(record.data.priority) == record.data.priority && record.data.priority <= 65535 &&
        floor(record.data.weight) == record.data.weight && record.data.weight <= 65535 &&
        floor(record.data.port) == record.data.port,
        true
      )
    ])
    error_message = "SRV priority, weight and port must be whole numbers; priority and weight at most 65535."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      upper(record.type) != "CAA" || record.data == null || try(
        floor(record.data.flags) == record.data.flags,
        true
      )
    ])
    error_message = "CAA flags must be a whole number."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      try(length(trimspace(record.content)) > 0, true)
    ])
    error_message = "Each DNS record content value must be a non-empty string."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      record.priority == null || upper(record.type) == "MX"
    ])
    error_message = "Record priority is only supported for MX records (SRV records set it in data.priority)."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      upper(record.type) != "CAA" || record.data == null || try(
        record.data.flags >= 0 && record.data.flags <= 255 &&
        contains(["issue", "issuewild", "iodef"], record.data.tag) &&
        length(trimspace(record.data.value)) > 0 &&
        record.data.priority == null && record.data.weight == null &&
        record.data.port == null && record.data.target == null,
        false
      )
    ])
    error_message = "CAA data requires flags (0-255), tag (issue, issuewild or iodef) and a non-empty value, and nothing else."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns_records) :
      upper(record.type) != "SRV" || record.data == null || try(
        record.data.priority >= 0 && record.data.weight >= 0 &&
        record.data.port >= 0 && record.data.port <= 65535 &&
        length(trimspace(record.data.target)) > 0 &&
        record.data.flags == null && record.data.tag == null && record.data.value == null,
        false
      )
    ])
    error_message = "SRV data requires priority, weight, port (0-65535) and a non-empty target, and nothing else."
  }
}

variable "zone_settings" {
  description = "Overrides for the default zone settings, plus the optional security_header (HSTS and nosniff). Null keeps the defaults and sends no security_header."
  type = object({
    always_use_https         = optional(string)
    automatic_https_rewrites = optional(string)
    min_tls_version          = optional(string)
    tls_1_3                  = optional(string)
    browser_check            = optional(string)
    brotli                   = optional(string)
    http3                    = optional(string)
    zero_rtt                 = optional(string)
    early_hints              = optional(string)
    rocket_loader            = optional(string)
    ssl                      = optional(string)
    security_header = optional(object({
      enabled            = bool
      max_age            = number
      include_subdomains = optional(bool)
      preload            = optional(bool)
      nosniff            = optional(bool)
    }))
  })
  default = null

  validation {
    condition = (
      try(var.zone_settings.min_tls_version, null) == null ? true :
      contains(["1.0", "1.1", "1.2", "1.3"], var.zone_settings.min_tls_version)
    )
    error_message = "zone_settings.min_tls_version must be one of: 1.0, 1.1, 1.2, 1.3."
  }

  validation {
    condition = (
      var.zone_settings == null ||
      try(var.zone_settings.security_header, null) == null ||
      try(var.zone_settings.security_header.max_age, 0) > 0
    )
    error_message = "zone_settings.security_header.max_age must be greater than 0."
  }

  validation {
    condition = (
      try(var.zone_settings.ssl, null) == null ? true :
      contains(["off", "flexible", "full", "strict"], var.zone_settings.ssl)
    )
    error_message = "zone_settings.ssl must be one of: off, flexible, full, strict."
  }
}

variable "zone_id_override" {
  description = "Zone ID to use instead of looking the zone up by domain. When set, the cloudflare_zone data source is skipped and the nameservers output is null."
  type        = string
  default     = null

  validation {
    condition     = var.zone_id_override == null || can(regex("^[0-9a-f]{32}$", var.zone_id_override))
    error_message = "zone_id_override must be a Cloudflare zone ID: 32 lowercase hexadecimal characters."
  }
}
