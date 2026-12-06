# Troubleshooting Guide

Common issues when running this module for Cloudflare + GitHub Pages.

## DNS Issues

### DNS records not propagating
- **Symptom:** `dig example.com` still returns old IPs.
- **Fix:** Wait up to 5 minutes. Cloudflare updates instantly, but global DNS resolvers may cache previous values. Use `dig @1.1.1.1 example.com` to query Cloudflare directly.
- **Extra:** Verify `terraform state list` shows the records. If missing, re-run `terraform apply`.

### CNAME returns `github.map.fastly.net`
- **Symptom:** `www.example.com` shows a Fastly endpoint instead of GitHub Pages.
- **Fix:** GitHub recently migrated Pages to Fastly. This is expected and works fine with Cloudflare.

### DNSSEC errors at registrar
- **Symptom:** Registrar rejects DS records.
- **Fix:** Confirm your registrar supports DNSSEC. `terraform output dnssec_ds_records` prints the complete DS record as one string. Its fields are in this order: key tag, algorithm, digest type, digest. If the registrar asks for them in separate fields, split the string on spaces; if it wants upper-case hex, convert the digest.

## HTTPS / SSL Problems

### HTTP 526 Invalid SSL certificate
- **Symptom:** Cloudflare returns 526 for a proxied GitHub Pages site.
- **Cause:** `ssl = "strict"` while GitHub serves its default `*.github.io` certificate (it cannot issue one for a proxied apex).
- **Fix:** Use `ssl = "full"` (the module default). If Automatic SSL/TLS is enabled on the zone it can switch the mode back to strict; check **SSL/TLS → Overview**.

### Cloudflare pending certificate
- **Symptom:** The edge certificate status sits at *Pending*.
- **Fix:** DNS must already point at Cloudflare AND GitHub must serve the site. Wait 15-30 minutes. Check **SSL/TLS → Edge Certificates** in Cloudflare for progress.

### GitHub Pages shows certificate mismatch
- **Symptom:** Visiting the site shows a GitHub certificate, not Cloudflare.
- **Fix:** Ensure Cloudflare proxy (orange cloud) is enabled for the CNAME. Terraform sets `proxied = true`, but if someone toggled it off in the UI, edit the record back to proxied or re-apply Terraform.

### HSTS locked me out
- **Symptom:** Browser refuses to load the site after disabling HTTPS.
- **Fix:** HSTS is sticky. Re-enable HTTPS and wait for the `max-age` to expire. For local testing, use a different subdomain or browser profile.

## Terraform Errors

### `Error 403: insufficient_permissions`
- **Cause:** API token missing permissions.
- **Fix:** Recreate the token with `Zone.DNS (Edit)`, `Zone.Zone Settings (Edit)`, `Zone.Zone (Read)`. Update your environment variable.

### 403 when creating a ruleset
- **Symptom:** Apply fails with 403 on `cloudflare_ruleset.security_headers`, `.cache` or `.redirect`.
- **Cause:** The token lacks the permission for that feature.
- **Fix:** Add `Transform Rules Edit` (`security_headers`), `Cache Rules Edit` (`cache_rules`) or `Single Redirect Edit` (`canonical_redirect`) to the token, scoped to the zone. Only enabled features need them.

### Error 20217 when creating a ruleset
- **Symptom:** Create fails with API error 20217 on a `cloudflare_ruleset` resource.
- **Cause:** The zone already has an entry-point ruleset in that phase, even one emptied in the dashboard. The module owns the entry point of each enabled phase.
- **Fix:** List them with `GET /zones/$ZONE_ID/rulesets`, then delete the old one via the API, or import it with `terraform import` using `zones/<zone_id>/<ruleset_id>` (the plan still replaces it if the name differs). If you need your own rules in that phase, leave the feature `null`.

### ERR_TOO_MANY_REDIRECTS after enabling canonical_redirect
- **Symptom:** The browser reports `ERR_TOO_MANY_REDIRECTS` (or `curl -IL` loops) on the apex or `www` once `canonical_redirect` is set.
- **Cause:** The direction is the opposite of the GitHub Pages custom domain. GitHub Pages redirects `www` to the apex when the custom domain is the apex, and the apex to `www` when it is `www`; the Cloudflare rule then sends the request back.
- **Fix:** Match the direction to **Settings → Pages → Custom domain**: apex custom domain, `canonical_redirect = "www_to_apex"`; `www` custom domain, `"apex_to_www"`. Alternatively change the Pages custom domain, or set `canonical_redirect = null`.

### `Error 404: zone not found`
- **Cause:** The domain is not in your Cloudflare account or you selected the wrong account.
- **Fix:** Double-check `var.domain`, ensure the zone is active in the dashboard, and confirm your token is scoped to the right zone.

### `Error: record already exists`
- **Cause:** DNS record already exists in Cloudflare outside Terraform.
- **Fix:** Delete the manual record or import it (`import` block, see the README) before running Terraform. Provider v5 no longer supports `allow_overwrite`, so Terraform cannot automatically replace live records.

### Terraform state drift
- **Cause:** Manual changes in Cloudflare.
- **Fix:** Run `terraform plan` regularly. If differences appear, decide whether to accept the manual change (by exporting/importing state) or revert it via Terraform.

## Performance Issues

### Site loads slowly on first visit
- **Fix:** Enable GitHub Pages' native build optimizations (minify CSS/JS) or serve pre-compressed assets. Cloudflare caches static files but cannot optimize bulky bundles.

### Stale HTML after deploy
- **Symptom:** The page renders unstyled or with missing assets after a deploy.
- **Cause:** With `cache_rules.html` enabled, Cloudflare serves cached HTML that references hashed assets the deploy deleted.
- **Fix:** Purge the Cloudflare cache on every deploy, from the pipeline or under **Caching → Configuration → Purge Cache**.

### Assets not updating after deploy
- **Fix:** GitHub Pages may cache aggressively. Append a version hash to asset filenames or query strings. You can also purge Cloudflare cache via dashboard (under **Caching → Configuration → Purge Cache**).

## API Rate Limits

### `HTTP status 429 Too Many Requests`
- **Cause:** Terraform apply loops or dozens of records at once.
- **Fix:** Wait 30 seconds and rerun. Breaking changes into smaller batches helps. Cloudflare Free plan allows 1,200 requests per five minutes per token.

## GitHub Pages Specific

### 404 after deploying
- **Cause:** Repository lacks `index.html` or the build failed.
- **Fix:** Check the **Pages** deployment in GitHub Actions or `Settings → Pages → Latest deployments`.

### Custom 404 not showing
- **Cause:** Cloudflare caches the previous version.
- **Fix:** Purge the cache. Or set a `Cache-Control` header on `404.html` to a small `max-age`.

## Still Stuck?

1. Run `terraform plan` and copy the error output (remove anything sensitive).
2. Gather logs/screenshots from Cloudflare or GitHub.
3. Open an issue: [GitHub Issues](https://github.com/malpanez/terraform-cloudflare-github-pages/issues).

Include:
- Terraform version (`terraform version`)
- Cloudflare zone name (if you can share it)
- Steps to reproduce

Custom setups: [miguel@homelabforge.dev](mailto:miguel@homelabforge.dev).
