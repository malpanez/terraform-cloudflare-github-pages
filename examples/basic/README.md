# Basic example

GitHub Pages apex (4 A + 4 AAAA records) and a `www` CNAME, with the module's default zone settings.
No HSTS (`zone_settings` is left at `null`).

```bash
cd examples/basic
cp terraform.tfvars.example terraform.tfvars
export CLOUDFLARE_API_TOKEN="..."
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Variables:

- `domain`: apex domain managed in Cloudflare.
- `dns_records`: A, AAAA and CNAME records (`content` is required in this example).

The provider block is empty: the Cloudflare provider reads `CLOUDFLARE_API_TOKEN` from the environment.
