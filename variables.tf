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

variable "security_headers" {
  description = <<-EOT
    Response security headers set by a Transform Rule (phase http_response_headers_transform).
    Null (the default) creates no ruleset; {} applies the baseline: X-Content-Type-Options,
    X-Frame-Options, Referrer-Policy and Permissions-Policy. A null attribute keeps its default;
    "" switches that header off. content_security_policy is off unless set. `custom` adds extra
    headers by name. HSTS is not set here: use zone_settings.security_header.
  EOT
  type = object({
    x_content_type_options  = optional(string, "nosniff")
    x_frame_options         = optional(string, "SAMEORIGIN")
    referrer_policy         = optional(string, "strict-origin-when-cross-origin")
    permissions_policy      = optional(string, "camera=(), geolocation=(), microphone=()")
    content_security_policy = optional(string, "")
    custom                  = optional(map(string), {})
  })
  default = null

  validation {
    condition = alltrue([
      for name in keys(try(var.security_headers.custom, {})) :
      can(regex("^[A-Za-z0-9!#$%&'*+.^_`|~-]+$", name))
    ])
    error_message = "security_headers.custom keys must be valid HTTP header names (RFC 7230 token characters only)."
  }

  validation {
    condition = alltrue([
      for name in keys(try(var.security_headers.custom, {})) :
      lower(name) != "strict-transport-security"
    ])
    error_message = "security_headers.custom must not set Strict-Transport-Security: HSTS is managed only by zone_settings.security_header."
  }

  validation {
    condition = alltrue([
      for name in keys(try(var.security_headers.custom, {})) :
      !can(regex("^(cf-|x-cf-)", lower(name)))
    ])
    error_message = "security_headers.custom must not set cf- or x-cf- headers: Cloudflare does not allow modifying them."
  }

  validation {
    condition = alltrue([
      for name in keys(try(var.security_headers.custom, {})) :
      !contains([
        "x-content-type-options",
        "x-frame-options",
        "referrer-policy",
        "permissions-policy",
        "content-security-policy",
      ], lower(name))
    ])
    error_message = "security_headers.custom must not repeat a built-in header (X-Content-Type-Options, X-Frame-Options, Referrer-Policy, Permissions-Policy, Content-Security-Policy): use its own attribute."
  }

  validation {
    condition = (
      length(distinct([for name in keys(try(var.security_headers.custom, {})) : lower(name)])) ==
      length(keys(try(var.security_headers.custom, {})))
    )
    error_message = "security_headers.custom must not name the same header twice in different case."
  }

  validation {
    condition = alltrue([
      for name in keys(try(var.security_headers.custom, {})) :
      !contains([
        "server",
        "set-cookie",
        "content-length",
        "transfer-encoding",
        "eh-cache-tag",
        "eh-cdn-cache-control",
      ], lower(name))
    ])
    error_message = "security_headers.custom must not set Server, Set-Cookie, Content-Length, Transfer-Encoding, EH-Cache-Tag or EH-CDN-Cache-Control: Cloudflare does not allow modifying Server or EH-* headers, Set-Cookie would remove cookies added by other Cloudflare products, and the others are framing headers."
  }

  validation {
    condition = alltrue([
      for value in concat(
        [
          try(var.security_headers.x_content_type_options, null),
          try(var.security_headers.x_frame_options, null),
          try(var.security_headers.referrer_policy, null),
          try(var.security_headers.permissions_policy, null),
          try(var.security_headers.content_security_policy, null),
        ],
        values(try(var.security_headers.custom, {})),
      ) :
      value == null ? true : !can(regex("[\\x00-\\x1f\\x7f]", value))
    ])
    error_message = "security_headers values must not contain control characters (CR, LF, NUL, tab or any other character below 0x20, or DEL)."
  }

  validation {
    condition = alltrue([
      for value in values(try(var.security_headers.custom, {})) :
      value != null && value != ""
    ])
    error_message = "security_headers.custom values must be non-empty: an empty or null value would be silently dropped."
  }

  validation {
    condition = var.security_headers == null ? true : length([
      for value in concat(
        [
          var.security_headers.x_content_type_options,
          var.security_headers.x_frame_options,
          var.security_headers.referrer_policy,
          var.security_headers.permissions_policy,
          var.security_headers.content_security_policy,
        ],
        values(var.security_headers.custom),
      ) : value if value != null && value != ""
    ]) > 0
    error_message = "security_headers must leave at least one header set: Cloudflare rejects a rule with an empty headers map (use null to disable the ruleset)."
  }
}

variable "cache_rules" {
  description = <<-EOT
    Cache Rules (phase http_request_cache_settings). Null (the default) creates no ruleset.
    `html` caches paths ending in / or .html (edge 7200 s, browser 600 s by default; purge the
    cache on every deploy). `static_assets` caches the given path prefixes for a year by default:
    use it only for fingerprinted files. `bypass_paths` are exact paths never cached; that rule is
    last, so it wins. TTLs are whole seconds from 1 to 31536000.
  EOT
  type = object({
    html = optional(object({
      edge_ttl    = optional(number, 7200)
      browser_ttl = optional(number, 600)
    }))
    static_assets = optional(object({
      path_prefixes = list(string)
      edge_ttl      = optional(number, 31536000)
      browser_ttl   = optional(number, 31536000)
    }))
    bypass_paths = optional(list(string), [])
  })
  default = null

  validation {
    condition = var.cache_rules == null ? true : try(
      var.cache_rules.html != null || var.cache_rules.static_assets != null || length(var.cache_rules.bypass_paths) > 0,
      false
    )
    error_message = "cache_rules must set at least one of html, static_assets or bypass_paths (use null to disable)."
  }

  validation {
    condition = try(var.cache_rules.static_assets, null) == null ? true : try(
      length(var.cache_rules.static_assets.path_prefixes) > 0,
      false
    )
    error_message = "cache_rules.static_assets.path_prefixes must list at least one path prefix."
  }

  validation {
    condition = alltrue([
      for path in concat(
        coalesce(try(tolist(var.cache_rules.static_assets.path_prefixes), null), []),
        coalesce(try(tolist(var.cache_rules.bypass_paths), null), []),
      ) :
      can(regex("^/[A-Za-z0-9._~/-]*$", path))
    ])
    error_message = "cache_rules paths must start with / and contain only letters, digits and . _ ~ / -."
  }

  validation {
    condition = alltrue([
      for ttl in [
        try(var.cache_rules.html.edge_ttl, null),
        try(var.cache_rules.html.browser_ttl, null),
        try(var.cache_rules.static_assets.edge_ttl, null),
        try(var.cache_rules.static_assets.browser_ttl, null),
      ] :
      ttl == null ? true : (floor(ttl) == ttl && ttl >= 1 && ttl <= 31536000)
    ])
    error_message = "cache_rules TTLs must be whole seconds between 1 and 31536000 (one year)."
  }
}

variable "canonical_redirect" {
  description = "Single Redirect (phase http_request_dynamic_redirect) to one canonical host: \"www_to_apex\" or \"apex_to_www\". 301, keeps the path and query string. Null (the default) creates no ruleset. The direction must match the GitHub Pages custom domain: an apex custom domain needs \"www_to_apex\", a www custom domain needs \"apex_to_www\"; the opposite direction loops forever against GitHub's own redirect. The rule always matches the apex or www host and ignores ruleset_hostnames."
  type        = string
  default     = null

  validation {
    condition     = var.canonical_redirect == null ? true : contains(["www_to_apex", "apex_to_www"], var.canonical_redirect)
    error_message = "canonical_redirect must be \"www_to_apex\" or \"apex_to_www\" (or null)."
  }
}

variable "ruleset_hostnames" {
  description = "Hostnames the security header and cache rules apply to, each the domain or a subdomain of it, lowercase. Null (the default) means the apex and www."
  type        = list(string)
  default     = null

  validation {
    condition = var.ruleset_hostnames == null ? true : (
      length(var.ruleset_hostnames) > 0 &&
      alltrue([
        for host in var.ruleset_hostnames :
        can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z0-9]([a-z0-9-]*[a-z0-9])?$", host)) &&
        (host == var.domain || trimsuffix(host, ".${var.domain}") != host)
      ])
    )
    error_message = "ruleset_hostnames must be a non-empty list of lowercase hostnames, each equal to the domain or ending in .<domain>."
  }
}
