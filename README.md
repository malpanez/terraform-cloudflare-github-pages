# terraform-cloudflare-github-pages

Terraform module that puts a GitHub Pages site (or any static host) behind Cloudflare: DNS records,
zone settings for TLS and performance, optional HSTS, and DNSSEC.

![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)
![Terraform >= 1.9](https://img.shields.io/badge/Terraform-%3E%3D%201.9-623CE4?logo=terraform)
![Cloudflare provider ~> 5.29](https://img.shields.io/badge/cloudflare-~%3E%205.29-F38020?logo=cloudflare)

## What the module manages

| Resource | What it does |
|----------|--------------|
| `cloudflare_dns_record` | One record per `dns_records` entry (A, AAAA, CNAME, MX, TXT, CAA, NS, SRV). |
| `cloudflare_zone_setting` | `always_use_https`, `automatic_https_rewrites`, `tls_1_3`, `browser_check`, `brotli`, `http3`, `0rtt`, `early_hints` on; `min_tls_version` 1.2; `rocket_loader` off; `ssl` = `full`. Override any of them in `zone_settings`. |
| `cloudflare_zone_setting` (`security_header`) | Only when `zone_settings.security_header` is set: HSTS (`max_age`, `include_subdomains`, `preload`) and `X-Content-Type-Options: nosniff`. Off by default. |
| `cloudflare_zone_dnssec` | Enables DNSSEC. Add the DS record from the `dnssec_ds_records` output at your registrar. |
| `cloudflare_ruleset` (`security_headers`, `cache`, `redirect`) | Only when `security_headers`, `cache_rules` or `canonical_redirect` is set: response security headers, cache rules and a canonical `www`/apex 301. See [Rulesets](#rulesets). |

The module does not create the zone itself. Everything above works on the Cloudflare Free plan.

### Why `ssl` defaults to `full`, not `strict`

With the apex proxied (orange cloud), GitHub Pages cannot complete its HTTP-01 check, so it never
issues a certificate for your domain and serves the default `*.github.io` one. Cloudflare's `strict`
mode rejects that certificate with HTTP 526; `full` still encrypts Cloudflare to origin but skips the
hostname check. Set `zone_settings = { ssl = "strict" }` only once GitHub serves a certificate valid
for your domain. If Automatic SSL/TLS is enabled on the zone it can override the manual mode: check
**SSL/TLS → Overview**.

## Requirements

| Tool | Version |
|------|---------|
| Terraform | >= 1.9 (variable validations reference other variables; `terraform test` uses `mock_provider`) |
| OpenTofu | the test suite also passes on OpenTofu 1.13 |
| Cloudflare provider | `~> 5.29` (locked to 5.29.0) |

`.terraform-version` pins the release used for development (1.17.2).

## Usage

The module configures no provider. Configure `cloudflare` in your root module and pass the token
through the environment: the provider reads `CLOUDFLARE_API_TOKEN` itself.

```hcl
terraform {
  required_version = ">= 1.3.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.29"
    }
  }
}

provider "cloudflare" {}

module "cloudflare_github_pages" {
  source = "github.com/malpanez/terraform-cloudflare-github-pages"

  domain = "example.com"

  dns_records = {
    apex_a_1 = { name = "@", type = "A", content = "185.199.108.153", proxied = true }
    apex_a_2 = { name = "@", type = "A", content = "185.199.109.153", proxied = true }
    apex_a_3 = { name = "@", type = "A", content = "185.199.110.153", proxied = true }
    apex_a_4 = { name = "@", type = "A", content = "185.199.111.153", proxied = true }
    www      = { name = "www", type = "CNAME", content = "yourusername.github.io", proxied = true }
  }

  zone_settings = {
    security_header = {
      enabled            = true
      max_age            = 31536000
      include_subdomains = true
      nosniff            = true
    }
  }
}
```

Pin `source` to a commit (`?ref=<sha>`) until the first tagged release.

Ready-to-run root modules live in [`examples/`](examples/):

- [`examples/basic`](examples/basic/): GitHub Pages A/AAAA records and a `www` CNAME, default settings.
- [`examples/advanced`](examples/advanced/): extra subdomains, TLS 1.3 minimum, HSTS with preload, CAA/SRV samples.

```bash
cd examples/basic
cp terraform.tfvars.example terraform.tfvars   # edit domain and records
export CLOUDFLARE_API_TOKEN="..."               # never commit it
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

### API token

Create a token at [Cloudflare → API Tokens](https://dash.cloudflare.com/profile/api-tokens) with
`Zone → Zone → Read`, `Zone → Zone Settings → Edit` and `Zone → DNS → Edit`, scoped to the one zone.
Each enabled ruleset feature needs one more permission (see [Rulesets](#rulesets)).

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `domain` | `string` | required | Apex domain of the zone; default record name. |
| `dns_records` | `map(object)` | required | Records keyed by a stable identifier. See below. |
| `zone_settings` | `object` | `null` | Overrides for the default zone settings; `security_header` enables HSTS/nosniff. |
| `zone_id_override` | `string` | `null` | 32-hex zone ID; skips the zone lookup. |
| `security_headers` | `object` | `null` | Response security headers; `{}` enables the baseline. See [Rulesets](#rulesets). |
| `cache_rules` | `object` | `null` | `html`, `static_assets` and `bypass_paths` cache rules. |
| `canonical_redirect` | `string` | `null` | `"www_to_apex"` or `"apex_to_www"`. |
| `ruleset_hostnames` | `list(string)` | `null` | Hostnames the rules apply to; `null` means the domain and `www.<domain>`. |

`dns_records` entries:

| Field | Type | Default | Notes |
|-------|------|---------|-------|
| `name` | `string` | `domain` | `@`, a relative label or an FQDN. |
| `type` | `string` | required | A, AAAA, CNAME, MX, TXT, CAA, NS or SRV. |
| `content` | `string` | `null` | Required for every type except CAA and SRV, which must not set it. |
| `data` | `object` | `null` | Required for CAA (`flags`, `tag`, `value`) and SRV (`priority`, `weight`, `port`, `target`); rejected for other types. |
| `proxied` | `bool` | `false` | |
| `ttl` | `number` | `1` | `1` means automatic. |
| `priority` | `number` | `null` | MX only. SRV priority goes in `data.priority`. |
| `comment` | `string` | `null` | |

```hcl
caa_issue = {
  type = "CAA"
  data = { flags = 0, tag = "issue", value = "letsencrypt.org" }
}
sip = {
  name = "_sip._tcp"
  type = "SRV"
  data = { priority = 10, weight = 5, port = 5060, target = "sip.example.net" }
}
```

A CAA record restricts which CAs may issue for the zone: list every CA you rely on, Cloudflare's
edge certificates included, before adding one.

## Outputs

| Name | Description |
|------|-------------|
| `zone_id` | Zone ID (looked up, or `zone_id_override`). |
| `zone_name` | Zone name from the lookup; `domain` when `zone_id_override` is set. |
| `nameservers` | Cloudflare nameservers; `null` when `zone_id_override` is set. |
| `dns_records_created` | Map of record key to `"name (type)"`. |
| `dnssec_status` | DNSSEC status. |
| `dnssec_ds_records` | DS record for the registrar. |
| `site_url` | `https://<domain>`. |
| `ruleset_ids` | Map with `security_headers`, `cache` and `redirect` ruleset IDs; each is `null` when that feature is off. |

## Rulesets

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

## Existing records

Provider v5 has no `allow_overwrite`: creating a record that already exists fails. Import existing
records first, from your root module with import blocks (Terraform >= 1.5; this module requires >= 1.9):

```hcl
import {
  to = module.cloudflare_github_pages.cloudflare_dns_record.this["apex_a_1"]
  id = "<zone_id>/<record_id>"
}
```

List record IDs with:

```bash
curl -s -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  "https://api.cloudflare.com/client/v4/zones/<zone_id>/dns_records?per_page=100" \
  | jq -r '.result[] | [.name, .type, .id] | @tsv'
```

## Development

```bash
terraform fmt -check -recursive
terraform init -backend=false && terraform validate
tflint --init && tflint --recursive --config "$PWD/.tflint.hcl"
terraform test
```

`terraform test` runs plan-only against a mocked provider: it needs no Cloudflare credentials and
touches no zone. Pass `--config "$PWD/.tflint.hcl"` so the examples are linted with the repository
rules, not tflint's defaults.

A dev container is included: Terraform 1.17.2, tflint 0.66.0, sops 3.13.3, age 1.3.2 and uv 0.13.9,
every download checksum-verified, with pre-commit installed when the container is created. Open the
folder in VS Code and choose **Reopen in Container**.

## Documentation

- [Setup guide](docs/SETUP.md)
- [GitHub Pages integration](docs/GITHUB_PAGES.md)
- [Cloudflare configuration](docs/CLOUDFLARE.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Changelog](CHANGELOG.md)

## FREE vs PRO

This repository is the free version.

| Feature | FREE | PRO |
|---------|------|-----|
| DNS, TLS settings, DNSSEC | ✅ | ✅ |
| HSTS + nosniff | ✅ opt-in | ✅ |
| Dev container, pre-commit | ✅ | ✅ |
| Security headers, cache rules, canonical redirect | ✅ opt-in (Free plan limits: 10 transform rules, 10 cache rules, 10 single redirects per zone) | ✅ |
| CI auto-deploy, drift detection | ❌ | ✅ |
| Encrypted state (SOPS + age) | ❌ | ✅ |
| Email support | ❌ | ✅ 30 days |

[Join the PRO waitlist](https://tally.so/r/eqqYzO).

## Support

- [Issues](https://github.com/malpanez/terraform-cloudflare-github-pages/issues) for bugs and questions
- Custom setups: [miguel@homelabforge.dev](mailto:miguel@homelabforge.dev)

## License

MIT. Built by [Miguel Alpañez Alcalde](https://homelabforge.dev).
