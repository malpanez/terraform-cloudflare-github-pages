# Advanced example

- Apex and `www` on GitHub Pages
- `blog` (CNAME to Hashnode) and `status` (unproxied A record, TTL 300)
- TLS 1.3 minimum, HSTS with `include_subdomains` and `preload`, nosniff
- Commented CAA and SRV records showing the `data` field

Only enable `preload` once every subdomain serves HTTPS: removal from browser preload lists is slow.

```bash
cd examples/advanced
cp terraform.tfvars.example terraform.tfvars
export CLOUDFLARE_API_TOKEN="..."
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```
