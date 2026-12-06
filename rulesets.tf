locals {
  ruleset_hostnames = distinct(
    var.ruleset_hostnames == null ? [var.domain, "www.${var.domain}"] : var.ruleset_hostnames
  )

  ruleset_host_scope = "(http.host in {${join(" ", [for host in local.ruleset_hostnames : "\"${host}\""])}})"

  security_header_values = var.security_headers == null ? {} : merge(
    {
      "X-Content-Type-Options"  = var.security_headers.x_content_type_options
      "X-Frame-Options"         = var.security_headers.x_frame_options
      "Referrer-Policy"         = var.security_headers.referrer_policy
      "Permissions-Policy"      = var.security_headers.permissions_policy
      "Content-Security-Policy" = var.security_headers.content_security_policy
    },
    var.security_headers.custom,
  )

  security_header_actions = {
    for name, value in local.security_header_values :
    name => {
      operation = "set"
      value     = value
    }
    if value != null && value != ""
  }

  # Every cache rule has the same shape (bypass carries null TTLs): concat() over rule objects of
  # different shapes panics Terraform, and [] vs a tuple in a conditional does not unify.
  cache_html          = try(var.cache_rules.html, null)
  cache_static_assets = try(var.cache_rules.static_assets, null)
  cache_bypass_paths  = try(var.cache_rules.bypass_paths, [])

  cache_rule_html = local.cache_html == null ? null : {
    ref         = "cache_html"
    description = "Cache HTML documents"
    expression  = "${local.ruleset_host_scope} and (ends_with(http.request.uri.path, \"/\") or ends_with(http.request.uri.path, \".html\"))"
    cache       = true
    edge_ttl = {
      mode    = "override_origin"
      default = local.cache_html.edge_ttl
    }
    browser_ttl = {
      mode    = "override_origin"
      default = local.cache_html.browser_ttl
    }
  }

  cache_rule_static_assets = local.cache_static_assets == null ? null : {
    ref         = "cache_static_assets"
    description = "Cache static assets"
    expression  = "${local.ruleset_host_scope} and (${join(" or ", [for prefix in local.cache_static_assets.path_prefixes : "starts_with(http.request.uri.path, \"${prefix}\")"])})"
    cache       = true
    edge_ttl = {
      mode    = "override_origin"
      default = local.cache_static_assets.edge_ttl
    }
    browser_ttl = {
      mode    = "override_origin"
      default = local.cache_static_assets.browser_ttl
    }
  }

  cache_rule_bypass = length(local.cache_bypass_paths) == 0 ? null : {
    ref         = "cache_bypass"
    description = "Never cache these paths"
    expression  = "${local.ruleset_host_scope} and (http.request.uri.path in {${join(" ", [for path in local.cache_bypass_paths : "\"${path}\""])}})"
    cache       = false
    edge_ttl    = null
    browser_ttl = null
  }

  # The last matching cache rule wins, so the bypass rule must stay last.
  cache_rule_list = [
    for rule in [local.cache_rule_html, local.cache_rule_static_assets, local.cache_rule_bypass] :
    rule if rule != null
  ]

  redirect_apex = var.domain
  redirect_www  = "www.${var.domain}"

  redirect_source_host = var.canonical_redirect == "apex_to_www" ? local.redirect_apex : local.redirect_www
  redirect_target_host = var.canonical_redirect == "apex_to_www" ? local.redirect_www : local.redirect_apex
}

resource "cloudflare_ruleset" "security_headers" {
  count = var.security_headers == null ? 0 : 1

  zone_id = local.zone_id
  name    = "security-headers"
  kind    = "zone"
  phase   = "http_response_headers_transform"

  rules = [
    {
      ref         = "security_headers"
      description = "Set security response headers"
      expression  = local.ruleset_host_scope
      action      = "rewrite"
      enabled     = true

      action_parameters = {
        headers = local.security_header_actions
      }
    }
  ]
}

resource "cloudflare_ruleset" "cache" {
  count = var.cache_rules == null ? 0 : 1

  zone_id = local.zone_id
  name    = "cache-rules"
  kind    = "zone"
  phase   = "http_request_cache_settings"

  rules = [
    for rule in local.cache_rule_list : {
      ref         = rule.ref
      description = rule.description
      expression  = rule.expression
      action      = "set_cache_settings"
      enabled     = true

      action_parameters = {
        cache       = rule.cache
        edge_ttl    = rule.edge_ttl
        browser_ttl = rule.browser_ttl
      }
    }
  ]
}

resource "cloudflare_ruleset" "redirect" {
  count = var.canonical_redirect == null ? 0 : 1

  zone_id = local.zone_id
  name    = "canonical-redirect"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = [
    {
      ref         = "canonical_redirect"
      description = "Redirect ${local.redirect_source_host} to ${local.redirect_target_host}"
      # The source host is the scope: ruleset_hostnames could leave it out and silence the redirect.
      expression = "(http.host eq \"${local.redirect_source_host}\")"
      action     = "redirect"
      enabled    = true

      action_parameters = {
        from_value = {
          status_code           = 301
          preserve_query_string = true
          target_url = {
            expression = "concat(\"https://${local.redirect_target_host}\", http.request.uri.path)"
          }
        }
      }
    }
  ]
}
