# Setup guide

From an active Cloudflare zone to DNS, TLS settings and DNSSEC managed by Terraform.

## 1. Prerequisites

- A Cloudflare account with the domain added and its nameservers pointing at Cloudflare (status *Active*).
- A GitHub Pages site (or another static host).
- Terraform >= 1.9, or the dev container in this repository.

```bash
terraform -version
```

## 2. Clone the repository

```bash
git clone https://github.com/malpanez/terraform-cloudflare-github-pages.git
cd terraform-cloudflare-github-pages
```

## 3. Create an API token

1. Cloudflare dashboard → **Profile → API Tokens → Create Token**, start from **Edit zone DNS**.
2. Permissions:
   - `Zone → Zone → Read`
   - `Zone → Zone Settings → Edit`
   - `Zone → DNS → Edit`
   - Only for the features you enable: `Transform Rules Edit` (`security_headers`), `Cache Rules Edit` (`cache_rules`), `Single Redirect Edit` (`canonical_redirect`)
3. **Zone Resources**: Include → Specific zone → your domain.
4. Create the token and export it in the shell that runs Terraform:

```bash
export CLOUDFLARE_API_TOKEN="..."
```

Do not write the token into a `.tf` or `.tfvars` file. The provider reads the environment variable.

## 4. Pick an example and set variables

The examples are the root modules you run; the repository root is the reusable module.

```bash
cd examples/basic        # or examples/advanced
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:

- `domain`: your apex domain.
- `dns_records`: point `www` at `yourusername.github.io`; add or remove entries as needed.
- `zone_settings` (advanced example): overrides and the optional `security_header` (HSTS, nosniff).

`terraform.tfvars` is ignored by Git.

## 5. Initialize

```bash
terraform init
```

Terraform downloads `cloudflare/cloudflare` 5.x.

## 6. Import records that already exist

Provider v5 has no `allow_overwrite`: creating a record that already exists fails. If the zone already
has the records, import them before the first apply. Add an `import` block to the example's `main.tf`
for each one (import blocks need Terraform >= 1.5; this module requires >= 1.9):

```hcl
import {
  to = module.cloudflare_github_pages.cloudflare_dns_record.this["apex_a_1"]
  id = "<zone_id>/<record_id>"
}
```

Record IDs:

```bash
curl -s -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  "https://api.cloudflare.com/client/v4/zones/<zone_id>/dns_records?per_page=100" \
  | jq -r '.result[] | [.name, .type, .content, .id] | @tsv'
```

## 7. Plan and apply

```bash
terraform plan -out=tfplan
```

Expect the DNS records you defined, one `cloudflare_zone_setting` per setting (plus `security_header`
if you set it) and `cloudflare_zone_dnssec`. Read the plan, then apply exactly that plan:

```bash
terraform apply tfplan
rm tfplan
```

The plan file can contain sensitive values: do not commit or share it.

## 8. Verify

- DNS: `dig +short example.com` and `dig +short www.example.com` return Cloudflare IPs for proxied
  records, and the GitHub Pages IPs or CNAME target for unproxied ones.
- HTTPS: the site loads over `https://`. With `security_header` set, the response carries
  `Strict-Transport-Security` and `X-Content-Type-Options: nosniff`.
- DNSSEC: add the value of `terraform output dnssec_ds_records` at your registrar; the Cloudflare
  dashboard then shows DNSSEC as active.

The default `ssl` mode is `full`. Switch to `strict` only once GitHub Pages serves a certificate valid
for your domain; otherwise Cloudflare returns HTTP 526.

## 9. Tests

From the repository root:

```bash
terraform init -backend=false
terraform test
```

The tests run `plan` against a mocked Cloudflare provider: no token, no API calls.

## 10. State

State stays local by default. It holds zone and record IDs, so keep it out of Git (`.gitignore`
already excludes it), on an encrypted disk, and backed up. Use a remote backend with locking if more
than one person or a CI job applies.

## 11. Changes and teardown

Edit `terraform.tfvars`, then `terraform plan -out=tfplan` and `terraform apply tfplan`.
`terraform destroy` removes what the module manages; read its plan first.

See [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for common errors.
