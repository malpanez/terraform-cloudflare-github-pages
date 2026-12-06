# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Removed (breaking)

- The module no longer configures the `cloudflare` provider and the `cloudflare_api_token`
  variable is gone. Configure the provider in the calling root module; it reads
  `CLOUDFLARE_API_TOKEN` from the environment. Reusable modules must not contain provider
  blocks, which also block `count`, `for_each` and `depends_on` on the module.
- Root `terraform.tfvars.example`: the examples under `examples/` are the entry points.

### Changed

- Minimum Terraform is 1.9 (was 1.3): the `ruleset_hostnames` validation compares against
  `domain`, and a validation that references another variable needs 1.9. Terraform 1.3-1.8 are
  out of support.
- Default `ssl` mode is `full` instead of `strict`. On a proxied GitHub Pages apex GitHub cannot
  issue its certificate, and `strict` answers HTTP 526. Set `ssl = "strict"` only once the origin
  certificate is valid for the domain.
- `dns_records[*].content` is optional. CAA and SRV records take the new `data` object
  (CAA: `flags`, `tag`, `value`; SRV: `priority`, `weight`, `port`, `target`) and no `content`;
  every other type requires `content` and rejects `data`. SRV `data.priority` is also sent as
  the record priority.
- The `cloudflare_zone` lookup is skipped when `zone_id_override` is set. In that case
  `zone_name` returns `domain` and `nameservers` returns `null`.
- `domain` must be lowercase (validation tightened; punycode `xn--` TLDs are accepted).
- New `dns_records` validations: `ttl` is 1 or 60-86400, proxied records need `ttl = 1`, SRV
  priority/weight/port and CAA flags are whole numbers, SRV priority and weight are at most 65535.
- `zone_id_override` must be a 32-character lowercase hex zone ID.
- `terraform {}` moved to `versions.tf`.

### Fixed

- A lowercase record `type` (for example `cname`) passed validation but was sent as written; the API
  returns upper case and `type` forces replacement, so every plan replaced the record. `type` is
  now sent in upper case.
- Record name expansion no longer doubles the domain for names that differ in case
  (`WWW.EXAMPLE.COM`), end with a dot (`www.example.com.`) or are empty. Names are lowercased and
  stripped of one trailing dot; `""`, `@` and the domain mean the apex.
- `dns_records = null` failed with a raw `values(null)` error; it is now rejected as an invalid value.
- Relative record names (`www`) are expanded to the FQDN the API stores, so they no longer show as a
  change on every refresh (provider 5.30.0 warns about it). `@` and the bare domain mean the apex.
- A partial `zone_settings` (for example only `min_tls_version`) dropped every default it did not
  mention; unset fields now keep their defaults.
- `zone_settings` validations failed with "Attempt to get attribute from null value" when
  `zone_settings` was null (the default) on older Terraform (reproduced on 1.7.0; 1.13.4
  short-circuits `||` and was not affected).
- CAA and SRV records passed validation but sent only `content`, which provider v5 does not
  accept for these types.
- Both examples failed `terraform init`: they had no `required_providers` and resolved
  `hashicorp/cloudflare`.
- `terraform test` failed: the validation runs omitted required variables. The suite now runs
  plan-only on a mocked provider, needs no credentials, and covers CAA, SRV, MX, the zone lookup
  and every validation.

### Added

- Opt-in `security_headers`: a response-headers transform ruleset (`x_content_type_options`,
  `x_frame_options`, `referrer_policy`, `permissions_policy`, optional `content_security_policy`
  and `custom` headers). `{}` enables the baseline; HSTS stays in `zone_settings.security_header`.
- Opt-in `cache_rules`: `html`, `static_assets` (explicit `path_prefixes`) and `bypass_paths`
  cache rules.
- Opt-in `canonical_redirect` (`www_to_apex` or `apex_to_www`): a 301 that keeps the query string.
  The direction must match the GitHub Pages custom domain (apex: `www_to_apex`; `www`:
  `apex_to_www`); the opposite loops forever (`ERR_TOO_MANY_REDIRECTS`).
- `security_headers` validations: at least one header must be non-empty, custom values must be
  non-empty and free of control characters, and `server`, `set-cookie`, `content-length`,
  `transfer-encoding`, `eh-cache-tag` and `eh-cdn-cache-control` are rejected as custom names.
- `ruleset_hostnames` scopes every rule to the listed hostnames (default: the domain and
  `www.<domain>`).
- `ruleset_ids` output: IDs of the three rulesets, `null` when the feature is off.
- Extra API token permissions, needed only for enabled features: `Transform Rules Edit`,
  `Cache Rules Edit`, `Single Redirect Edit`.
- `.tflint.hcl`: `tflint-ruleset-terraform` 0.17.0 with the recommended preset plus naming,
  documentation, typing and standard-structure rules.
- `outputs.tf` in both examples.
