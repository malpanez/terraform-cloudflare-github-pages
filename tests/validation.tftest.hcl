mock_provider "cloudflare" {}

variables {
  domain           = "example.com"
  zone_id_override = "0123456789abcdef0123456789abcdef"
  dns_records      = {}
}

run "rejects_invalid_domain" {
  command = plan

  variables {
    domain = "not a domain"
  }

  expect_failures = [
    var.domain,
  ]
}

run "rejects_unknown_record_type" {
  command = plan

  variables {
    dns_records = {
      bad = {
        type    = "WRONG"
        content = "value"
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_priority_on_non_mx" {
  command = plan

  variables {
    dns_records = {
      apex = {
        type     = "A"
        content  = "192.0.2.1"
        priority = 1
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_priority_on_srv" {
  command = plan

  variables {
    dns_records = {
      srv = {
        name     = "_sip._tcp"
        type     = "SRV"
        priority = 10
        data = {
          priority = 10
          weight   = 5
          port     = 5060
          target   = "sip.example.net"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_blank_content" {
  command = plan

  variables {
    dns_records = {
      apex = {
        type    = "A"
        content = "  "
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_missing_content" {
  command = plan

  variables {
    dns_records = {
      apex = {
        type = "A"
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_data_on_a_record" {
  command = plan

  variables {
    dns_records = {
      apex = {
        type    = "A"
        content = "192.0.2.1"
        data = {
          tag = "issue"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_caa_without_data" {
  command = plan

  variables {
    dns_records = {
      caa = {
        type    = "CAA"
        content = "0 issue \"letsencrypt.org\""
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_caa_with_content_and_data" {
  command = plan

  variables {
    dns_records = {
      caa = {
        type    = "CAA"
        content = "0 issue \"letsencrypt.org\""
        data = {
          flags = 0
          tag   = "issue"
          value = "letsencrypt.org"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_caa_invalid_tag" {
  command = plan

  variables {
    dns_records = {
      caa = {
        type = "CAA"
        data = {
          flags = 0
          tag   = "issuer"
          value = "letsencrypt.org"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_caa_with_srv_fields" {
  command = plan

  variables {
    dns_records = {
      caa = {
        type = "CAA"
        data = {
          flags = 0
          tag   = "issue"
          value = "letsencrypt.org"
          port  = 443
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_srv_without_data" {
  command = plan

  variables {
    dns_records = {
      srv = {
        name    = "_sip._tcp"
        type    = "SRV"
        content = "10 5 5060 sip.example.net"
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_srv_missing_port" {
  command = plan

  variables {
    dns_records = {
      srv = {
        name = "_sip._tcp"
        type = "SRV"
        data = {
          priority = 10
          weight   = 5
          target   = "sip.example.net"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_invalid_min_tls_version" {
  command = plan

  variables {
    zone_settings = {
      min_tls_version = "0.9"
    }
  }

  expect_failures = [
    var.zone_settings,
  ]
}

run "rejects_invalid_security_header_max_age" {
  command = plan

  variables {
    zone_settings = {
      security_header = {
        enabled = true
        max_age = 0
      }
    }
  }

  expect_failures = [
    var.zone_settings,
  ]
}

run "rejects_invalid_ssl_mode" {
  command = plan

  variables {
    zone_settings = {
      ssl = "invalid"
    }
  }

  expect_failures = [
    var.zone_settings,
  ]
}

run "rejects_malformed_zone_id_override" {
  command = plan

  variables {
    zone_id_override = "fake-zone-id"
  }

  expect_failures = [
    var.zone_id_override,
  ]
}

run "rejects_uppercase_domain" {
  command = plan

  variables {
    domain = "Example.COM"
  }

  expect_failures = [
    var.domain,
  ]
}

run "rejects_ttl_below_minimum" {
  command = plan

  variables {
    dns_records = {
      r = {
        type    = "A"
        content = "192.0.2.1"
        ttl     = 30
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_ttl_above_maximum" {
  command = plan

  variables {
    dns_records = {
      r = {
        type    = "A"
        content = "192.0.2.1"
        ttl     = 86401
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_fractional_ttl" {
  command = plan

  variables {
    dns_records = {
      r = {
        type    = "A"
        content = "192.0.2.1"
        ttl     = 60.5
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_proxied_with_explicit_ttl" {
  command = plan

  variables {
    dns_records = {
      r = {
        type    = "A"
        content = "192.0.2.1"
        proxied = true
        ttl     = 300
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_srv_priority_above_range" {
  command = plan

  variables {
    dns_records = {
      r = {
        name = "_sip._tcp"
        type = "SRV"
        data = {
          priority = 65536
          weight   = 5
          port     = 5060
          target   = "sip.example.net"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_srv_weight_above_range" {
  command = plan

  variables {
    dns_records = {
      r = {
        name = "_sip._tcp"
        type = "SRV"
        data = {
          priority = 10
          weight   = 65536
          port     = 5060
          target   = "sip.example.net"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_srv_fractional_port" {
  command = plan

  variables {
    dns_records = {
      r = {
        name = "_sip._tcp"
        type = "SRV"
        data = {
          priority = 10
          weight   = 5
          port     = 5060.5
          target   = "sip.example.net"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_srv_fractional_priority" {
  command = plan

  variables {
    dns_records = {
      r = {
        name = "_sip._tcp"
        type = "SRV"
        data = {
          priority = 1.5
          weight   = 5
          port     = 5060
          target   = "sip.example.net"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_caa_flags_above_range" {
  command = plan

  variables {
    dns_records = {
      r = {
        type = "CAA"
        data = {
          flags = 256
          tag   = "issue"
          value = "letsencrypt.org"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}

run "rejects_caa_fractional_flags" {
  command = plan

  variables {
    dns_records = {
      r = {
        type = "CAA"
        data = {
          flags = 1.5
          tag   = "issue"
          value = "letsencrypt.org"
        }
      }
    }
  }

  expect_failures = [
    var.dns_records,
  ]
}
