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

Only enable `preload` once every subdomain serves HTTPS. HSTS is configured only here; the other
headers come from the `security_headers` ruleset (section 6).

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
- **Caching → Cache Rules**: default caching works for static assets. The module creates cache rules only when `cache_rules` is set (section 6).
- **Speed → Optimization**: Brotli, HTTP/3, and Early Hints are already enabled.

## 5. Free Plan Limits to Remember

- **Rulesets**: 10 transform rules, 10 cache rules and 10 single redirects per zone.
- **Workers**: Not used here. You can add them manually later.
- **Rate Limiting**: Absent on Free. Consider upgrading if you expect high traffic or attacks.

## 6. Rulesets

Three opt-in features, all `null` (off) by default. Each manages one Cloudflare ruleset and works on the
Free plan (10 transform rules, 10 cache rules and 10 single redirects per zone).

| Input | Phase | Ruleset name |
|-------|-------|--------------|
| `security_headers` | `http_response_headers_transform` | `security-headers` |
| `cache_rules` | `http_request_cache_settings` | `cache-rules` |
| `canonical_redirect` | `http_request_dynamic_redirect` | `canonical-redirect` |

```hcl
security_headers = {}

cache_rules = {
  html = {}
  static_assets = {
    path_prefixes = ["/assets/"]
  }
  bypass_paths = ["/status.json"]
}

canonical_redirect = "www_to_apex"
```

To disable a feature, set it back to `null` (or remove it): Terraform destroys that ruleset.

**`security_headers`**: `{}` enables the baseline.

| Field | Default | Notes |
|-------|---------|-------|
| `x_content_type_options` | `nosniff` | |
| `x_frame_options` | `SAMEORIGIN` | |
| `referrer_policy` | `strict-origin-when-cross-origin` | |
| `permissions_policy` | `camera=(), geolocation=(), microphone=()` | |
| `content_security_policy` | `""` (off) | A generic CSP breaks sites, so none is set unless you provide one. |
| `custom` | `{}` | Extra headers, `name = value`. |

An attribute set to `null` takes its default; `""` turns that one header off. `custom` rejects
`Strict-Transport-Security` (HSTS stays in `zone_settings.security_header`), names starting with
`cf-` or `x-cf-`, the five built-in header names, invalid header names, and the names `server`,
`set-cookie`, `content-length`, `transfer-encoding`, `eh-cache-tag` and `eh-cdn-cache-control`. At least
one header must end up non-empty, custom values must be non-empty, and no value may contain control
characters (including CR and LF).
Do not also enable the Managed Transform "Add security headers": the two overlap.

**`cache_rules`**: at least one of the three fields must be set.

| Field | Default | Notes |
|-------|---------|-------|
| `html` | unset | Paths ending in `/` or `.html`. `edge_ttl` 7200, `browser_ttl` 600 (seconds). |
| `static_assets` | unset | `path_prefixes` is required and non-empty; there are no default prefixes, because a one-year TTL is only safe for fingerprinted files. `edge_ttl` and `browser_ttl` default to 31536000. |
| `bypass_paths` | `[]` | Exact paths that are never cached. |

Rules are created in the order html, static assets, bypass: the last matching cache rule wins, so
bypass comes last. Paths must match `^/[A-Za-z0-9._~/-]*$`; TTLs are whole seconds from 1 to 31536000.
Cloudflare's "Edge and Browser Cache TTL" docs give a minimum Edge Cache TTL of 2 hours (7200 s) on Free
and 1 hour (3600 s) on Pro. Values below the plan's minimum may be rejected or raised by Cloudflare (not
verified against the API); the default `html` `edge_ttl` of 7200 meets the Free minimum.

The `html` rule matches paths ending in `/` or `.html` (case-sensitive). Extensionless pretty URLs
(`/about` served from `about.html`) are not matched and keep default caching. A `.html` file under a
`static_assets` prefix gets the static TTL, because later rules win.

With `html` enabled, purge the Cloudflare cache on every deploy: cached HTML can reference hashed
assets that the deploy deleted.

**`canonical_redirect`**: `"www_to_apex"` or `"apex_to_www"`. Issues a 301 and keeps the query string.
It must match the custom domain set in GitHub Pages: GitHub Pages itself redirects `www` to the apex when
the Pages custom domain is the apex, and the apex to `www` when it is `www`. An apex custom domain needs
`"www_to_apex"`, a `www` custom domain needs `"apex_to_www"`. The opposite direction loops forever
(`ERR_TOO_MANY_REDIRECTS`).

**`ruleset_hostnames`**: hostnames the header and cache rules apply to; default `[domain, "www.<domain>"]`.
Those rule expressions are scoped to them, so they are not applied to other proxied subdomains. The
canonical redirect matches only its source host (`www.<domain>` or the apex) and ignores this list.
Each entry must be a lowercase hostname equal to the domain or ending in `.<domain>`.

```hcl
ruleset_hostnames = ["example.com", "www.example.com", "docs.example.com"]
```

Things to know before enabling:

- **Entry-point conflict.** The module owns the zone entry point of each enabled phase. If the zone
  already has one, even one emptied in the dashboard, create fails with API error 20217. List entry points
  with `GET /zones/$ZONE_ID/rulesets`, then delete the old one via the API or import it with
  `terraform import` using `zones/<zone_id>/<ruleset_id>` (the plan still replaces it if the name
  differs). If you need your own rules in a phase, leave that feature `null`. Dashboard edits to a
  managed ruleset are overwritten.
- **Token permissions** are needed only for enabled features: `Transform Rules Edit` for
  `security_headers`, `Cache Rules Edit` for `cache_rules`, `Single Redirect Edit` for
  `canonical_redirect`.
- Rules act only on proxied records. Single Redirects run first; cache rules run late.

## 7. Extending the Setup

Here are safe additions you can layer on without leaving the Free plan:

- Cache rules beyond the ones in section 6 (not the legacy Page Rules).
- **WAF custom rules** (the successor to Firewall Rules) for simple allow/block conditions.

Anything beyond the module inputs is not managed by this module.

## 8. Change Management Tips

- Run `terraform plan` before every `apply`. Cloudflare APIs are fast; mistakes propagate instantly.
- Use [Cloudflare Audit Logs](https://developers.cloudflare.com/fundamentals/setup/account/account-logs/) (available on higher tiers) to track manual changes.
- For teams, enable account-level 2FA and consider SCIM provisioning.

---

For common issues, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md). See the [advanced example](../examples/advanced) for overrides.
