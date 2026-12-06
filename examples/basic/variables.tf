variable "domain" {
  description = "Apex domain managed in Cloudflare"
  type        = string
}

variable "dns_records" {
  description = "DNS records for GitHub Pages (A, AAAA and CNAME only in this example)"
  type = map(object({
    name    = optional(string)
    type    = string
    content = string
    proxied = optional(bool, false)
    ttl     = optional(number, 1)
    comment = optional(string)
  }))
}
