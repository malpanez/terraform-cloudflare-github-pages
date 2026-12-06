variable "domain" {
  description = "Apex domain managed in Cloudflare"
  type        = string
}

variable "dns_records" {
  description = "DNS records to manage; see the module's dns_records variable for the content/data rules"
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
}

variable "zone_settings" {
  description = "Zone setting overrides and the optional security_header (HSTS, nosniff)"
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
}
