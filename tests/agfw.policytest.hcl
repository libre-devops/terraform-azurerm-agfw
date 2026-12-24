policytest {
  targets = ["agfw.policy.hcl"]
}

# What the module builds when only the required inputs are given, with an Https listener, and an Http one
# that redirects to it.
resource "azurerm_application_gateway" "module_defaults" {
  attrs = {
    sku         = [{ tier = "WAF_v2" }]
    ssl_policy  = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20220101", min_protocol_version = null, disabled_protocols = null }]
    ssl_profile = []
    http_listener = [
      { name = "web-https", protocol = "Https" },
      { name = "web-http", protocol = "Http" },
    ]
    request_routing_rule = [
      { http_listener_name = "web-https", redirect_configuration_name = null },
      { http_listener_name = "web-http", redirect_configuration_name = "to-https" },
    ]
  }
}

# Without an ssl_policy, Azure applies AppGwSslPolicy20220101.
resource "azurerm_application_gateway" "tls_policy_left_out" {
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = []
    ssl_profile          = [{ ssl_policy = [] }]
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

resource "azurerm_application_gateway" "other_modern_tls_policies" {
  attrs = {
    sku        = [{ tier = "WAF_v2" }]
    ssl_policy = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20220101S", min_protocol_version = null, disabled_protocols = null }]
    ssl_profile = [
      { ssl_policy = [{ policy_type = "Custom", policy_name = null, min_protocol_version = "TLSv1_2", disabled_protocols = null }] },
      { ssl_policy = [{ policy_type = "CustomV2", policy_name = null, min_protocol_version = "TLSv1_3", disabled_protocols = null }] },
      { ssl_policy = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20170401S", min_protocol_version = null, disabled_protocols = null }] },
    ]
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

resource "azurerm_application_gateway" "no_firewall" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "Standard_v2" }]
    ssl_policy           = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20220101", min_protocol_version = null, disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

resource "azurerm_application_gateway" "old_predefined_tls_policy" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20170401", min_protocol_version = null, disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

resource "azurerm_application_gateway" "custom_policy_with_tls_1_1" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = "Custom", policy_name = null, min_protocol_version = "TLSv1_1", disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

resource "azurerm_application_gateway" "tls_policy_with_no_minimum" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = null, policy_name = null, min_protocol_version = null, disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# Naming both old versions closes them as well.
resource "azurerm_application_gateway" "old_protocols_disabled" {
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = null, policy_name = null, min_protocol_version = null, disabled_protocols = ["TLSv1_0", "TLSv1_1"] }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# TLS 1.1 is still open.
resource "azurerm_application_gateway" "only_one_old_protocol_disabled" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = null, policy_name = null, min_protocol_version = null, disabled_protocols = ["TLSv1_0"] }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# TLS 1.0 is still open.
resource "azurerm_application_gateway" "only_tls_1_1_disabled" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = null, policy_name = null, min_protocol_version = null, disabled_protocols = ["TLSv1_1"] }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# With Predefined, the provider drops min_protocol_version.
resource "azurerm_application_gateway" "minimum_ignored_by_predefined" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20150501", min_protocol_version = "TLSv1_2", disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# With Custom, the provider drops policy_name.
resource "azurerm_application_gateway" "name_ignored_by_custom" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = "Custom", policy_name = "AppGwSslPolicy20220101", min_protocol_version = "TLSv1_0", disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# Without a policy_type, the provider drops min_protocol_version.
resource "azurerm_application_gateway" "minimum_without_a_type" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = null, policy_name = null, min_protocol_version = "TLSv1_2", disabled_protocols = [] }]
    ssl_profile          = []
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# A listener's profile overrides the gateway's policy.
resource "azurerm_application_gateway" "old_tls_in_a_profile" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20220101", min_protocol_version = null, disabled_protocols = null }]
    ssl_profile          = [{ ssl_policy = [{ policy_type = "Custom", policy_name = null, min_protocol_version = "TLSv1_0", disabled_protocols = null }] }]
    http_listener        = [{ name = "web-https", protocol = "Https" }]
    request_routing_rule = [{ http_listener_name = "web-https", redirect_configuration_name = null }]
  }
}

# The module's examples do this, because they have no certificate. The module's own check warns as well.
resource "azurerm_application_gateway" "served_over_http" {
  expect_failure = true
  attrs = {
    sku                  = [{ tier = "WAF_v2" }]
    ssl_policy           = [{ policy_type = "Predefined", policy_name = "AppGwSslPolicy20220101", min_protocol_version = null, disabled_protocols = null }]
    ssl_profile          = []
    http_listener        = [{ name = "web-http", protocol = "Http" }]
    request_routing_rule = [{ http_listener_name = "web-http", redirect_configuration_name = null }]
  }
}

# What the module builds when only the required inputs are given.
resource "azurerm_web_application_firewall_policy" "module_defaults" {
  attrs = {
    policy_settings = [{ enabled = true, mode = "Prevention", request_body_check = true }]
    managed_rules = [{
      managed_rule_set = [{ type = "Microsoft_DefaultRuleSet" }, { type = "Microsoft_BotManagerRuleSet" }]
    }]
  }
}

resource "azurerm_web_application_firewall_policy" "switched_off" {
  expect_failure = true
  attrs = {
    policy_settings = [{ enabled = false, mode = "Prevention", request_body_check = true }]
    managed_rules = [{
      managed_rule_set = [{ type = "Microsoft_DefaultRuleSet" }, { type = "Microsoft_BotManagerRuleSet" }]
    }]
  }
}

resource "azurerm_web_application_firewall_policy" "detection_only" {
  expect_failure = true
  attrs = {
    policy_settings = [{ enabled = true, mode = "Detection", request_body_check = true }]
    managed_rules = [{
      managed_rule_set = [{ type = "Microsoft_DefaultRuleSet" }, { type = "Microsoft_BotManagerRuleSet" }]
    }]
  }
}

resource "azurerm_web_application_firewall_policy" "request_body_skipped" {
  expect_failure = true
  attrs = {
    policy_settings = [{ enabled = true, mode = "Prevention", request_body_check = false }]
    managed_rules = [{
      managed_rule_set = [{ type = "Microsoft_DefaultRuleSet" }, { type = "Microsoft_BotManagerRuleSet" }]
    }]
  }
}

# The provider sends no settings at all then, and Azure decides the mode.
resource "azurerm_web_application_firewall_policy" "settings_left_out" {
  expect_failure = true
  attrs = {
    policy_settings = []
    managed_rules = [{
      managed_rule_set = [{ type = "Microsoft_DefaultRuleSet" }, { type = "Microsoft_BotManagerRuleSet" }]
    }]
  }
}

resource "azurerm_web_application_firewall_policy" "owasp_rule_set" {
  expect_failure = true
  attrs = {
    policy_settings = [{ enabled = true, mode = "Prevention", request_body_check = true }]
    managed_rules = [{
      managed_rule_set = [{ type = "OWASP" }, { type = "Microsoft_BotManagerRuleSet" }]
    }]
  }
}

resource "azurerm_web_application_firewall_policy" "no_bot_rules" {
  expect_failure = true
  attrs = {
    policy_settings = [{ enabled = true, mode = "Prevention", request_body_check = true }]
    managed_rules = [{
      managed_rule_set = [{ type = "Microsoft_DefaultRuleSet" }]
    }]
  }
}
