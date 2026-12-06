# Cloudflare Configuration Deep Dive

What the module configures in Cloudflare and why. Everything here works on the Free plan.

## 1. Zone Settings Overview

Terraform applies a curated set of [zone settings](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zone_setting). Each setting is selected to maximize security and performance without breaking GitHub Pages.

| Setting | Value | Why it matters |
|---------|-------|----------------|
| `always_use_https` | `on` | Redirects every HTTP request to HTTPS automatically. |
| `automatic_https_rewrites` | `on` | Fixes mixed-content issues by rewriting `http` links to `https`. |
| `min_tls_version` | `1.2` | Blocks legacy TLS for stronger security. |
| `tls_1_3` | `on` | Enables faster TLS handshakes with modern browsers. |
| `browser_check` | `on` | Drops requests from known bad bots. |
| `brotli` | `on` | Compresses text-based assets better than gzip. |
| `http3` | `on` | Activates QUIC/HTTP3 for improved latency on flaky networks. |
| `zero_rtt` | `on` | Allows returning visitors to resume sessions instantly. |
| `early_hints` | `on` | Tells browsers which assets to preload before the response completes. |
| `rocket_loader` | `off` | Avoids script reordering issues that sometimes break static sites. |
| `ssl` | `full` | Encrypts Cloudflare to origin without checking the hostname. GitHub Pages cannot issue a certificate for a proxied apex, so `strict` returns HTTP 526; switch to `strict` once the origin certificate is valid for your domain. |

Override any of these through `zone_settings`; settings you leave out keep the defaults. For example:

```hcl
zone_settings = {
  min_tls_version = "1.3"
  rocket_loader   = "on"
}
```

## 2. Security Headers

Off by default. Setting `zone_settings.security_header` makes Cloudflare add HSTS and, with `nosniff = true`,
`X-Content-Type-Options: nosniff`:

```hcl
zone_settings = {
  security_header = {
    enabled            = true
    max_age            = 63072000
    include_subdomains = true
    preload            = true
    nosniff            = true
  }
}
```

Only enable `preload` once every subdomain serves HTTPS. The module does not set other headers (CSP,
X-Frame-Options, Referrer-Policy).

## 3. DNSSEC

Terraform enables [DNSSEC](https://developers.cloudflare.com/dns/dnssec/) automatically via `cloudflare_zone_dnssec`. Benefits:

- Protects against DNS spoofing.
- Works with any registrar that supports DS records.

Steps to finish setup:

1. Run `terraform output dnssec_ds_records`.
2. Copy the DS record values.
3. Paste them into your domain registrar (not Cloudflare, the origin registrar).

Cloudflare handles the rest. Propagation can take up to 24 hours; expect a green **Enabled** badge afterward.

## 4. Analytics and Caching

Although this repo does not configure analytics directly, you get a lot for free:

- **Analytics → Web Analytics**: privacy-first insights without JavaScript.
- **Caching → Cache Rules**: default caching works for static assets. The module creates no cache rules.
- **Speed → Optimization**: Brotli, HTTP/3, and Early Hints are already enabled.

## 5. Free Plan Limits to Remember

- **Rulesets**: Single Redirect rules are limited. This FREE template does not create redirects, so you stay within limits.
- **Workers**: Not used here. You can add them manually later.
- **Rate Limiting**: Absent on Free. Consider upgrading if you expect high traffic or attacks.

## 6. Extending the Setup

Here are safe additions you can layer on without leaving the Free plan:

- **Cache Rules** (not the legacy Page Rules) to cache HTML at the edge.
- **WAF custom rules** (the successor to Firewall Rules) for simple allow/block conditions.

These are not managed by this module.

## 7. Change Management Tips

- Run `terraform plan` before every `apply`. Cloudflare APIs are fast; mistakes propagate instantly.
- Use [Cloudflare Audit Logs](https://developers.cloudflare.com/fundamentals/setup/account/account-logs/) (available on higher tiers) to track manual changes.
- For teams, enable account-level 2FA and consider SCIM provisioning.

---

For common issues, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md). See the [advanced example](../examples/advanced) for overrides.
