# GitHub Pages Integration

How to connect a Cloudflare-managed domain to a GitHub Pages site. The steps are the same for user/organization and project sites.

## 1. Pick Your Pages Mode

| Type | URL Pattern | Best For | Notes |
|------|-------------|----------|-------|
| **User/Org** | `username.github.io` | Personal sites | One per account |
| **Project** | `username.github.io/project` | App docs, product microsites | Supports custom domains |

Both are supported. The Terraform example assumes a user site because that is the fastest path to a root custom domain.

## 2. Enable GitHub Pages

1. Open your repository on GitHub.
2. Go to **Settings → Pages**.
3. Choose a source:
   - **Deploy from a branch**: select `main` and `/ (root)`.
   - Alternatively, use GitHub Actions for more control.
4. Click **Save** and wait for the confirmation banner.

> Tip: If you are deploying a static site generator (Hugo, Astro, etc.) use the built-in GitHub Actions workflow to build and publish automatically.

## 3. Add the Custom Domain

Still under **Settings → Pages**:

1. Enter your apex domain (e.g., `example.com`) in **Custom domain**.
2. Click **Save**.
3. GitHub will issue a DNS check. Ignore it for now—we are about to create the DNS records with Terraform.

Cloudflare serves the edge certificate. While the apex is proxied, GitHub usually cannot issue its own certificate for the domain (its check cannot see the origin) and serves `*.github.io`, which is why the module defaults `ssl` to `full` rather than `strict`. **Enforce HTTPS** may stay unavailable in GitHub in that state; Cloudflare's `always_use_https` covers the redirect.

## 4. Configure DNS via Terraform

In `examples/basic/terraform.tfvars` (or your own root module) define the records:

```hcl
dns_records = {
  apex_a_1 = { name = "@", type = "A",    content = "185.199.108.153", proxied = true }
  apex_a_2 = { name = "@", type = "A",    content = "185.199.109.153", proxied = true }
  apex_aaaa_1 = { name = "@", type = "AAAA", content = "2606:50c0:8000::153", proxied = true }

  www = {
    name    = "www"
    type    = "CNAME"
    content = "yourusername.github.io"
    proxied = true
  }
}
```

Apply with:

```bash
export CLOUDFLARE_API_TOKEN="..."
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Proxied records route every request through Cloudflare before it reaches GitHub Pages.

## 5. Verify Everything

### DNS

```bash
dig +short example.com
dig +short AAAA example.com
dig +short www.example.com
```

Proxied records resolve to Cloudflare IPs; unproxied ones to GitHub's IPs or `yourusername.github.io`.

### HTTPS

1. Visit `https://www.example.com` and `https://example.com`.
2. Check the certificate (browser lock icon): it is Cloudflare's edge certificate.
3. Use [https://www.ssllabs.com/ssltest/](https://www.ssllabs.com/ssltest/) for an external scan (takes a few minutes).

### Redirects

- GitHub redirects between `www` and the apex when both are configured for Pages. The module creates no redirect rules.

## 6. Managing Subdomains

Need `docs.example.com` or `status.example.com`?

1. Add another entry to `dns_records` (CNAME or A/AAAA).
2. Point it to the appropriate host (could be another Pages project, Vercel, Netlify, etc.).
3. `terraform plan -out=tfplan`, then `terraform apply tfplan`.

Proxied records get Cloudflare's edge certificate and the zone settings.

## 7. Continuous Deployment

GitHub Pages reacts to:

- Pushing to the selected branch.
- Merging PRs into that branch.
- Triggering manual redeploys from the **Pages** settings.

If your repository uses `main`, the cycle is:

1. Commit code.
2. Push to GitHub.
3. GitHub builds the site.
4. Cloudflare serves it; cached assets may need a purge (see the troubleshooting guide).

## 8. Useful Extras

- **Custom 404/redirects**: create a `404.html` or `_redirects` file (static site generator dependent).
- **Analytics**: enable Cloudflare Web Analytics (zero code) under **Analytics → Web Analytics**.

---
