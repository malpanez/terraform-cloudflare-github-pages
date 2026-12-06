mock_provider "cloudflare" {
  mock_data "cloudflare_zone" {
    defaults = {
      id           = "fedcba9876543210fedcba9876543210"
      zone_id      = "fedcba9876543210fedcba9876543210"
      name         = "example.com"
      status       = "active"
      name_servers = ["ns1.example.com", "ns2.example.com"]
    }
  }
}

variables {
  domain           = "example.com"
  zone_id_override = "0123456789abcdef0123456789abcdef"
  dns_records      = {}
}

run "plan_defaults" {
  command = plan

  variables {
    dns_records = {
      apex = {
        type    = "A"
        content = "185.199.108.153"
        proxied = true
      }
      www = {
        name    = "www"
        type    = "CNAME"
        content = "user.github.io"
        proxied = true
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["apex"].proxied == true
    error_message = "Apex record should be proxied"
  }

  assert {
    condition     = cloudflare_dns_record.this["apex"].name == "example.com"
    error_message = "A record without a name must default to the apex domain"
  }

  assert {
    condition     = cloudflare_dns_record.this["www"].name == "www.example.com"
    error_message = "A relative name must be expanded to the FQDN the API stores"
  }

  assert {
    condition     = cloudflare_dns_record.this["apex"].ttl == 1 && cloudflare_dns_record.this["apex"].comment == null
    error_message = "ttl must default to 1 (automatic) and comment to null"
  }

  assert {
    condition     = cloudflare_dns_record.this["www"].type == "CNAME"
    error_message = "www record must be a CNAME"
  }

  assert {
    condition     = cloudflare_zone_setting.zone_settings["always_use_https"].value == "on"
    error_message = "always_use_https must default to on"
  }

  assert {
    condition     = cloudflare_zone_setting.zone_settings["ssl"].value == "full"
    error_message = "TLS mode must default to full"
  }

  assert {
    condition     = cloudflare_zone_setting.zone_settings["zero_rtt"].setting_id == "0rtt"
    error_message = "zero_rtt must map to the 0rtt setting id"
  }

  assert {
    condition     = length(cloudflare_zone_setting.security_header) == 0
    error_message = "No security_header setting without zone_settings.security_header"
  }

  assert {
    condition     = cloudflare_zone_dnssec.this.status == "active"
    error_message = "DNSSEC must remain active"
  }

  assert {
    condition     = length(data.cloudflare_zone.main) == 0
    error_message = "The zone lookup must be skipped when zone_id_override is set"
  }

  assert {
    condition     = output.zone_id == "0123456789abcdef0123456789abcdef" && output.zone_name == "example.com" && output.nameservers == null
    error_message = "With zone_id_override: zone_id is the override, zone_name the domain, nameservers null"
  }
}

run "plan_zone_lookup" {
  command = plan

  variables {
    zone_id_override = null
    dns_records = {
      apex = {
        type    = "A"
        content = "185.199.108.153"
      }
    }
  }

  assert {
    condition     = length(data.cloudflare_zone.main) == 1
    error_message = "The zone must be looked up when zone_id_override is null"
  }

  assert {
    condition     = cloudflare_dns_record.this["apex"].zone_id == "fedcba9876543210fedcba9876543210"
    error_message = "Records must use the zone ID from the lookup"
  }

  assert {
    condition     = output.zone_name == "example.com" && output.nameservers == tolist(["ns1.example.com", "ns2.example.com"])
    error_message = "zone_name and nameservers must come from the zone lookup"
  }
}

run "plan_caa_record" {
  command = plan

  variables {
    dns_records = {
      caa = {
        type = "CAA"
        data = {
          flags = 0
          tag   = "issue"
          value = "letsencrypt.org"
        }
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["caa"].data.tag == "issue" && cloudflare_dns_record.this["caa"].data.value == "letsencrypt.org"
    error_message = "CAA tag and value must be sent in data"
  }

  assert {
    condition     = cloudflare_dns_record.this["caa"].priority == null && cloudflare_dns_record.this["caa"].data.port == null
    error_message = "A CAA record must not carry priority or SRV fields"
  }
}

run "plan_srv_record" {
  command = plan

  variables {
    dns_records = {
      xmpp = {
        name = "_xmpp-client._tcp"
        type = "SRV"
        data = {
          priority = 5
          weight   = 0
          port     = 5222
          target   = "xmpp.example.net"
        }
      }
    }
  }

  assert {
    condition = (
      cloudflare_dns_record.this["xmpp"].data.port == 5222 &&
      cloudflare_dns_record.this["xmpp"].data.weight == 0 &&
      cloudflare_dns_record.this["xmpp"].data.target == "xmpp.example.net"
    )
    error_message = "SRV weight, port and target must be sent in data"
  }

  assert {
    condition     = cloudflare_dns_record.this["xmpp"].data.priority == 5 && cloudflare_dns_record.this["xmpp"].priority == 5
    error_message = "SRV priority must be sent in data and mirrored to the record priority"
  }
}

run "plan_mx_record" {
  command = plan

  variables {
    dns_records = {
      mx = {
        type     = "MX"
        content  = "mail.example.net"
        priority = 10
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["mx"].priority == 10 && cloudflare_dns_record.this["mx"].data == null
    error_message = "MX priority must be passed through and no data sent"
  }
}

run "plan_security_header" {
  command = plan

  variables {
    zone_settings = {
      min_tls_version = "1.3"
      security_header = {
        enabled            = true
        max_age            = 31536000
        include_subdomains = true
        nosniff            = true
      }
    }
  }

  assert {
    condition     = cloudflare_zone_setting.zone_settings["min_tls_version"].value == "1.3"
    error_message = "User zone settings must override the defaults"
  }

  assert {
    condition     = cloudflare_zone_setting.zone_settings["ssl"].value == "full"
    error_message = "Defaults not overridden must be kept"
  }

  assert {
    condition = (
      cloudflare_zone_setting.security_header[0].value.strict_transport_security.max_age == 31536000 &&
      cloudflare_zone_setting.security_header[0].value.strict_transport_security.include_subdomains == true &&
      cloudflare_zone_setting.security_header[0].value.strict_transport_security.nosniff == true &&
      cloudflare_zone_setting.security_header[0].value.strict_transport_security.preload == null
    )
    error_message = "security_header must send the HSTS values as given, unset ones as null"
  }

  assert {
    condition     = !contains(keys(cloudflare_zone_setting.zone_settings), "security_header")
    error_message = "security_header must not be sent as a plain zone setting"
  }
}

run "plan_record_name_forms" {
  command = plan

  variables {
    dns_records = {
      at = {
        name    = "@"
        type    = "A"
        content = "192.0.2.1"
      }
      domain = {
        name    = "example.com"
        type    = "A"
        content = "192.0.2.1"
      }
      fqdn = {
        name    = "www.example.com"
        type    = "A"
        content = "192.0.2.1"
      }
      upper = {
        name    = "WWW.EXAMPLE.COM"
        type    = "A"
        content = "192.0.2.1"
      }
      dot = {
        name    = "www.example.com."
        type    = "A"
        content = "192.0.2.1"
      }
      empty = {
        name    = ""
        type    = "A"
        content = "192.0.2.1"
      }
      upper_domain = {
        name    = "EXAMPLE.com"
        type    = "A"
        content = "192.0.2.1"
      }
      relative_dot = {
        name    = "www."
        type    = "A"
        content = "192.0.2.1"
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["at"].name == "example.com"
    error_message = "Name \"@\" must resolve to example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["domain"].name == "example.com"
    error_message = "Name \"example.com\" must resolve to example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["fqdn"].name == "www.example.com"
    error_message = "Name \"www.example.com\" must resolve to www.example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["upper"].name == "www.example.com"
    error_message = "Name \"WWW.EXAMPLE.COM\" must resolve to www.example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["dot"].name == "www.example.com"
    error_message = "Name \"www.example.com.\" must resolve to www.example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["empty"].name == "example.com"
    error_message = "Name \"\" must resolve to example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["upper_domain"].name == "example.com"
    error_message = "Name \"EXAMPLE.com\" must resolve to example.com"
  }

  assert {
    condition     = cloudflare_dns_record.this["relative_dot"].name == "www.example.com"
    error_message = "Name \"www.\" must resolve to www.example.com"
  }
}

run "plan_type_is_uppercased" {
  command = plan

  variables {
    dns_records = {
      lower = {
        name    = "www"
        type    = "cname"
        content = "user.github.io"
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["lower"].type == "CNAME"
    error_message = "A lowercase type must be sent as CNAME"
  }
}

run "plan_punycode_domain" {
  command = plan

  variables {
    domain = "example.xn--p1ai"
    dns_records = {
      www = {
        name    = "www"
        type    = "A"
        content = "192.0.2.1"
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["www"].name == "www.example.xn--p1ai"
    error_message = "A punycode TLD must be accepted"
  }
}
