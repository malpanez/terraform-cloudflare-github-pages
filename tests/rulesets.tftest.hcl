mock_provider "cloudflare" {}

variables {
  domain           = "example.com"
  zone_id_override = "0123456789abcdef0123456789abcdef"
  dns_records      = {}
}

run "defaults_off" {
  command = plan

  assert {
    condition = (
      length(cloudflare_ruleset.security_headers) == 0 &&
      length(cloudflare_ruleset.cache) == 0 &&
      length(cloudflare_ruleset.redirect) == 0
    )
    error_message = "All three rulesets must be off by default"
  }

  assert {
    condition = (
      output.ruleset_ids.security_headers == null &&
      output.ruleset_ids.cache == null &&
      output.ruleset_ids.redirect == null
    )
    error_message = "ruleset_ids must be null for every feature that is off"
  }
}

run "security_headers_baseline" {
  command = plan

  variables {
    security_headers = {}
  }

  assert {
    condition     = length(cloudflare_ruleset.security_headers) == 1 && length(cloudflare_ruleset.cache) == 0 && length(cloudflare_ruleset.redirect) == 0
    error_message = "Only the security_headers ruleset must exist"
  }

  assert {
    condition = (
      cloudflare_ruleset.security_headers[0].phase == "http_response_headers_transform" &&
      cloudflare_ruleset.security_headers[0].name == "security-headers" &&
      cloudflare_ruleset.security_headers[0].kind == "zone" &&
      cloudflare_ruleset.security_headers[0].zone_id == "0123456789abcdef0123456789abcdef"
    )
    error_message = "security_headers must be a zone ruleset in the response header transform phase named security-headers"
  }

  assert {
    condition = (
      cloudflare_ruleset.security_headers[0].rules[0].action == "rewrite" &&
      length(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) == 4
    )
    error_message = "The baseline must rewrite exactly four headers"
  }

  assert {
    condition = (
      { for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : lower(k) => h.value } == {
        "x-content-type-options" = "nosniff"
        "x-frame-options"        = "SAMEORIGIN"
        "referrer-policy"        = "strict-origin-when-cross-origin"
        "permissions-policy"     = "camera=(), geolocation=(), microphone=()"
      }
    )
    error_message = "The baseline header names and values do not match the spec"
  }

  assert {
    condition     = alltrue([for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : h.operation == "set"])
    error_message = "Every header must use the set operation"
  }

  assert {
    condition     = !contains([for k in keys(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) : lower(k)], "content-security-policy")
    error_message = "CSP must be absent by default"
  }

  assert {
    condition     = !contains([for k in keys(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) : lower(k)], "strict-transport-security")
    error_message = "HSTS must never be set by the ruleset"
  }

  assert {
    condition     = cloudflare_ruleset.security_headers[0].rules[0].expression == "(http.host in {\"example.com\" \"www.example.com\"})"
    error_message = "The default host scope must be the apex and www"
  }

  assert {
    condition = alltrue([
      for r in cloudflare_ruleset.security_headers[0].rules :
      r.ref != null && r.ref != "" && r.expression == "(http.host in {\"example.com\" \"www.example.com\"})"
    ])
    error_message = "Every rule needs a non-empty ref and a host scope"
  }
}

run "security_headers_null_attribute_uses_default" {
  command = plan

  variables {
    security_headers = {
      x_frame_options = null
    }
  }

  assert {
    condition = (
      length(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) == 4 &&
      { for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : lower(k) => h.value }["x-frame-options"] == "SAMEORIGIN"
    )
    error_message = "A null attribute must yield the default value"
  }
}

run "security_headers_csp_set" {
  command = plan

  variables {
    security_headers = {
      content_security_policy = "default-src 'self'"
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) == 5
    error_message = "Setting a CSP must add a fifth header"
  }

  assert {
    condition = (
      { for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : lower(k) => h }["content-security-policy"].value == "default-src 'self'" &&
      { for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : lower(k) => h }["content-security-policy"].operation == "set"
    )
    error_message = "The CSP must be sent verbatim with the set operation"
  }
}

run "security_headers_one_disabled" {
  command = plan

  variables {
    security_headers = {
      x_frame_options = ""
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) == 3
    error_message = "An empty string must switch one header off"
  }

  assert {
    condition     = !contains([for k in keys(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) : lower(k)], "x-frame-options")
    error_message = "x-frame-options must be absent when set to an empty string"
  }

  assert {
    condition     = contains([for k in keys(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) : lower(k)], "x-content-type-options")
    error_message = "The other headers must stay"
  }
}

run "security_headers_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "Cross-Origin-Opener-Policy" = "same-origin"
      }
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) == 5
    error_message = "A custom header must be added to the four baseline headers"
  }

  assert {
    condition = (
      { for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : lower(k) => h }["cross-origin-opener-policy"].value == "same-origin" &&
      { for k, h in cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers : lower(k) => h }["cross-origin-opener-policy"].operation == "set"
    )
    error_message = "The custom header must be sent with the set operation"
  }
}

run "cache_html_only" {
  command = plan

  variables {
    cache_rules = {
      html = {}
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.cache) == 1 && length(cloudflare_ruleset.security_headers) == 0 && length(cloudflare_ruleset.redirect) == 0
    error_message = "Only the cache ruleset must exist"
  }

  assert {
    condition = (
      cloudflare_ruleset.cache[0].phase == "http_request_cache_settings" &&
      cloudflare_ruleset.cache[0].name == "cache-rules" &&
      cloudflare_ruleset.cache[0].kind == "zone"
    )
    error_message = "cache must be a zone ruleset in the cache settings phase named cache-rules"
  }

  assert {
    condition     = length(cloudflare_ruleset.cache[0].rules) == 1
    error_message = "html alone must produce exactly one rule"
  }

  assert {
    condition = (
      cloudflare_ruleset.cache[0].rules[0].action == "set_cache_settings" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.cache == true &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.edge_ttl.mode == "override_origin" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.edge_ttl.default == 7200 &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.browser_ttl.mode == "override_origin" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.browser_ttl.default == 600
    )
    error_message = "html must override the origin with the 7200 s edge and 600 s browser defaults"
  }

  assert {
    condition     = cloudflare_ruleset.cache[0].rules[0].expression == "(http.host in {\"example.com\" \"www.example.com\"}) and (ends_with(http.request.uri.path, \"/\") or ends_with(http.request.uri.path, \".html\"))"
    error_message = "The html rule must match paths ending in / or .html within the host scope"
  }

  assert {
    condition     = alltrue([for r in cloudflare_ruleset.cache[0].rules : r.ref != null && r.ref != ""])
    error_message = "Every cache rule needs a non-empty ref"
  }
}

run "cache_html_custom_ttl" {
  command = plan

  variables {
    cache_rules = {
      html = {
        edge_ttl    = 300
        browser_ttl = 60
      }
    }
  }

  assert {
    condition = (
      cloudflare_ruleset.cache[0].rules[0].action_parameters.edge_ttl.default == 300 &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.browser_ttl.default == 60
    )
    error_message = "Custom html TTLs must reach the rule"
  }
}

run "cache_static_assets" {
  command = plan

  variables {
    cache_rules = {
      static_assets = {
        path_prefixes = ["/assets/", "/img/"]
      }
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.cache[0].rules) == 1
    error_message = "static_assets alone must produce exactly one rule"
  }

  assert {
    condition = (
      cloudflare_ruleset.cache[0].rules[0].action == "set_cache_settings" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.cache == true &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.edge_ttl.mode == "override_origin" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.edge_ttl.default == 31536000 &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.browser_ttl.mode == "override_origin" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.browser_ttl.default == 31536000
    )
    error_message = "static_assets must default to a one-year override"
  }

  assert {
    condition     = cloudflare_ruleset.cache[0].rules[0].expression == "(http.host in {\"example.com\" \"www.example.com\"}) and (starts_with(http.request.uri.path, \"/assets/\") or starts_with(http.request.uri.path, \"/img/\"))"
    error_message = "The static rule must match every prefix within the host scope"
  }
}

run "cache_all" {
  command = plan

  variables {
    cache_rules = {
      html = {}
      static_assets = {
        path_prefixes = ["/assets/"]
        edge_ttl      = 86400
        browser_ttl   = 3600
      }
      bypass_paths = ["/sw.js", "/live.json"]
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.cache[0].rules) == 3
    error_message = "html, static_assets and bypass must produce three rules"
  }

  assert {
    condition = (
      cloudflare_ruleset.cache[0].rules[0].expression == "(http.host in {\"example.com\" \"www.example.com\"}) and (ends_with(http.request.uri.path, \"/\") or ends_with(http.request.uri.path, \".html\"))" &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.cache == true &&
      cloudflare_ruleset.cache[0].rules[1].expression == "(http.host in {\"example.com\" \"www.example.com\"}) and (starts_with(http.request.uri.path, \"/assets/\"))" &&
      cloudflare_ruleset.cache[0].rules[1].action_parameters.edge_ttl.default == 86400 &&
      cloudflare_ruleset.cache[0].rules[1].action_parameters.browser_ttl.default == 3600
    )
    error_message = "Rule order must be html, then static_assets"
  }

  assert {
    condition = (
      cloudflare_ruleset.cache[0].rules[length(cloudflare_ruleset.cache[0].rules) - 1].action_parameters.cache == false &&
      cloudflare_ruleset.cache[0].rules[length(cloudflare_ruleset.cache[0].rules) - 1].expression == "(http.host in {\"example.com\" \"www.example.com\"}) and (http.request.uri.path in {\"/sw.js\" \"/live.json\"})"
    )
    error_message = "The last cache rule must be the bypass (cache = false), since the last matching rule wins"
  }

  assert {
    condition     = length([for r in cloudflare_ruleset.cache[0].rules : r if r.action_parameters.cache == false]) == 1
    error_message = "Only the bypass rule may disable caching"
  }

  assert {
    condition = (
      alltrue([for r in cloudflare_ruleset.cache[0].rules : r.ref != null && r.ref != ""]) &&
      length(distinct([for r in cloudflare_ruleset.cache[0].rules : r.ref])) == 3
    )
    error_message = "Every cache rule needs a distinct non-empty ref"
  }
}

run "cache_bypass_only" {
  command = plan

  variables {
    cache_rules = {
      bypass_paths = ["/sw.js"]
    }
  }

  assert {
    condition = (
      length(cloudflare_ruleset.cache[0].rules) == 1 &&
      cloudflare_ruleset.cache[0].rules[0].action_parameters.cache == false &&
      cloudflare_ruleset.cache[0].rules[0].expression == "(http.host in {\"example.com\" \"www.example.com\"}) and (http.request.uri.path in {\"/sw.js\"})"
    )
    error_message = "bypass_paths alone must produce one cache = false rule"
  }
}

run "redirect_www_to_apex" {
  command = plan

  variables {
    canonical_redirect = "www_to_apex"
  }

  assert {
    condition     = length(cloudflare_ruleset.redirect) == 1 && length(cloudflare_ruleset.security_headers) == 0 && length(cloudflare_ruleset.cache) == 0
    error_message = "Only the redirect ruleset must exist"
  }

  assert {
    condition = (
      cloudflare_ruleset.redirect[0].phase == "http_request_dynamic_redirect" &&
      cloudflare_ruleset.redirect[0].name == "canonical-redirect" &&
      cloudflare_ruleset.redirect[0].kind == "zone"
    )
    error_message = "redirect must be a zone ruleset in the dynamic redirect phase named canonical-redirect"
  }

  assert {
    condition = (
      length(cloudflare_ruleset.redirect[0].rules) == 1 &&
      cloudflare_ruleset.redirect[0].rules[0].action == "redirect" &&
      cloudflare_ruleset.redirect[0].rules[0].action_parameters.from_value.status_code == 301 &&
      cloudflare_ruleset.redirect[0].rules[0].action_parameters.from_value.preserve_query_string == true
    )
    error_message = "The redirect must be one 301 rule that preserves the query string"
  }

  assert {
    condition     = cloudflare_ruleset.redirect[0].rules[0].action_parameters.from_value.target_url.expression == "concat(\"https://example.com\", http.request.uri.path)"
    error_message = "www_to_apex must target the apex and keep the path"
  }

  assert {
    condition     = cloudflare_ruleset.redirect[0].rules[0].expression == "(http.host eq \"www.example.com\")"
    error_message = "www_to_apex must match requests for the www host"
  }

  assert {
    condition     = cloudflare_ruleset.redirect[0].rules[0].ref != null && cloudflare_ruleset.redirect[0].rules[0].ref != ""
    error_message = "The redirect rule needs a non-empty ref"
  }
}

run "redirect_apex_to_www" {
  command = plan

  variables {
    canonical_redirect = "apex_to_www"
  }

  assert {
    condition = (
      length(cloudflare_ruleset.redirect[0].rules) == 1 &&
      cloudflare_ruleset.redirect[0].rules[0].action == "redirect" &&
      cloudflare_ruleset.redirect[0].rules[0].action_parameters.from_value.status_code == 301 &&
      cloudflare_ruleset.redirect[0].rules[0].action_parameters.from_value.preserve_query_string == true
    )
    error_message = "The redirect must be one 301 rule that preserves the query string"
  }

  assert {
    condition     = cloudflare_ruleset.redirect[0].rules[0].action_parameters.from_value.target_url.expression == "concat(\"https://www.example.com\", http.request.uri.path)"
    error_message = "apex_to_www must target the www host and keep the path"
  }

  assert {
    condition     = cloudflare_ruleset.redirect[0].rules[0].expression == "(http.host eq \"example.com\")"
    error_message = "apex_to_www must match requests for the apex host"
  }
}

run "custom_hostnames_scope" {
  command = plan

  variables {
    ruleset_hostnames = ["example.com", "blog.example.com"]
    security_headers  = {}
    cache_rules = {
      html         = {}
      bypass_paths = ["/sw.js"]
    }
  }

  assert {
    condition     = cloudflare_ruleset.security_headers[0].rules[0].expression == "(http.host in {\"example.com\" \"blog.example.com\"})"
    error_message = "The headers rule must be scoped to the custom hostnames only"
  }

  assert {
    condition = (
      length(cloudflare_ruleset.cache[0].rules) == 2 &&
      cloudflare_ruleset.cache[0].rules[0].expression == "(http.host in {\"example.com\" \"blog.example.com\"}) and (ends_with(http.request.uri.path, \"/\") or ends_with(http.request.uri.path, \".html\"))" &&
      cloudflare_ruleset.cache[0].rules[1].expression == "(http.host in {\"example.com\" \"blog.example.com\"}) and (http.request.uri.path in {\"/sw.js\"})"
    )
    error_message = "Every cache rule must be scoped to the custom hostnames only"
  }
}

run "all_features_on" {
  command = plan

  variables {
    security_headers   = {}
    cache_rules        = { html = {} }
    canonical_redirect = "www_to_apex"
  }

  assert {
    condition = (
      length(cloudflare_ruleset.security_headers) == 1 &&
      length(cloudflare_ruleset.cache) == 1 &&
      length(cloudflare_ruleset.redirect) == 1
    )
    error_message = "All three rulesets must be creatable together"
  }
}

run "rejects_hsts_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "Strict-Transport-Security" = "max-age=31536000"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_hsts_custom_lowercase" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "strict-transport-security" = "max-age=31536000"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_cf_header" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "CF-Cache-Status" = "HIT"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_x_cf_header" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-CF-Thing" = "1"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_builtin_header_in_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-Frame-Options" = "DENY"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_crlf_in_value" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-Test" = "ok\r\nSet-Cookie: a=b"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_bad_header_name" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "Bad Header" = "x"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_empty_cache_rules" {
  command = plan

  variables {
    cache_rules = {}
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_bad_bypass_path" {
  command = plan

  variables {
    cache_rules = {
      bypass_paths = ["/a\" or true or \"b"]
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_relative_bypass_path" {
  command = plan

  variables {
    cache_rules = {
      bypass_paths = ["sw.js"]
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_bad_prefix" {
  command = plan

  variables {
    cache_rules = {
      static_assets = {
        path_prefixes = ["/assets/ x"]
      }
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_empty_path_prefixes" {
  command = plan

  variables {
    cache_rules = {
      static_assets = {
        path_prefixes = []
      }
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_ttl_zero" {
  command = plan

  variables {
    cache_rules = {
      html = {
        edge_ttl = 0
      }
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_ttl_fractional" {
  command = plan

  variables {
    cache_rules = {
      html = {
        browser_ttl = 1.5
      }
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_ttl_over_one_year" {
  command = plan

  variables {
    cache_rules = {
      static_assets = {
        path_prefixes = ["/assets/"]
        edge_ttl      = 31536001
      }
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_bad_canonical_redirect" {
  command = plan

  variables {
    canonical_redirect = "sideways"
  }

  expect_failures = [
    var.canonical_redirect,
  ]
}

run "rejects_hostname_outside_domain" {
  command = plan

  variables {
    ruleset_hostnames = ["example.com", "evil.com"]
  }

  expect_failures = [
    var.ruleset_hostnames,
  ]
}

run "rejects_hostname_suffix_lookalike" {
  command = plan

  variables {
    ruleset_hostnames = ["badexample.com"]
  }

  expect_failures = [
    var.ruleset_hostnames,
  ]
}

run "rejects_uppercase_hostname" {
  command = plan

  variables {
    ruleset_hostnames = ["WWW.example.com"]
  }

  expect_failures = [
    var.ruleset_hostnames,
  ]
}

run "redirect_ignores_ruleset_hostnames" {
  command = plan

  variables {
    ruleset_hostnames  = ["example.com"]
    canonical_redirect = "www_to_apex"
  }

  assert {
    condition     = cloudflare_ruleset.redirect[0].rules[0].expression == "(http.host eq \"www.example.com\")"
    error_message = "The redirect must match its source host even when ruleset_hostnames leaves it out"
  }
}

run "rejects_header_case_duplicate" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-Test" = "a"
        "x-test" = "b"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_empty_ruleset_hostnames" {
  command = plan

  variables {
    ruleset_hostnames = []
  }

  expect_failures = [
    var.ruleset_hostnames,
  ]
}

run "rejects_null_path_prefixes" {
  command = plan

  variables {
    cache_rules = {
      static_assets = {
        path_prefixes = null
      }
    }
  }

  expect_failures = [
    var.cache_rules,
  ]
}

run "rejects_all_headers_empty" {
  command = plan

  variables {
    security_headers = {
      x_content_type_options = ""
      x_frame_options        = ""
      referrer_policy        = ""
      permissions_policy     = ""
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "all_builtin_off_with_custom_is_valid" {
  command = plan

  variables {
    security_headers = {
      x_content_type_options = ""
      x_frame_options        = ""
      referrer_policy        = ""
      permissions_policy     = ""
      custom                 = { "X-Test" = "1" }
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers) == 1 && contains(keys(cloudflare_ruleset.security_headers[0].rules[0].action_parameters.headers), "X-Test")
    error_message = "A custom header alone must satisfy the at-least-one-header rule"
  }
}

run "rejects_empty_custom_value" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-Test" = ""
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_null_custom_value" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-Test" = null
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_tab_in_value" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "X-Test" = "a\tb"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_nul_in_value" {
  command = plan

  variables {
    security_headers = {
      content_security_policy = "default-src 'self'\u0000"
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_del_in_value" {
  command = plan

  variables {
    security_headers = {
      referrer_policy = "no-referrer\u007f"
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_denylisted_custom_headers" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "Server" = "x"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_set_cookie_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "set-cookie" = "a=b"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_content_length_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "Content-Length" = "0"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_transfer_encoding_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "Transfer-Encoding" = "chunked"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_eh_cache_tag_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "EH-Cache-Tag" = "x"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}

run "rejects_eh_cdn_cache_control_custom" {
  command = plan

  variables {
    security_headers = {
      custom = {
        "EH-CDN-Cache-Control" = "x"
      }
    }
  }

  expect_failures = [
    var.security_headers,
  ]
}
