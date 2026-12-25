# The secure defaults of this module's application gateways and their firewall policies, and no plain HTTP.
# In an HCP Terraform or Terraform Enterprise policy set they check every azurerm_application_gateway and
# azurerm_web_application_firewall_policy in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_application_gateway" "firewall_tier" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::anytrue([for sku in attrs.sku : sku.tier == "WAF_v2"])
    error_message = "Set name and tier to WAF_v2 in sku, and firewall_policy_id to a firewall policy, which Azure requires in that tier, so that a web application firewall can inspect the requests. Ignore this if another firewall, such as Azure Front Door's, already does."
  }
}

resource_policy "azurerm_application_gateway" "tls_1_2_or_later" {
  enforcement_level = "advisory"

  locals {
    # No ssl_policy block is fine: Azure then applies AppGwSslPolicy20220101. The blocks inside
    # ssl_profile override the gateway's policy for the listeners that use them. The lists are not joined,
    # because the gateway's own is unknown in the plan when it is left out, and then all of them would be.
    tls_policies = core::concat([attrs.ssl_policy], [for profile in attrs.ssl_profile : profile.ssl_policy])
  }

  enforce {
    # The provider sends only one of these: disabled_protocols if there are any, else policy_name for
    # Predefined, else min_protocol_version for Custom and CustomV2. The others are dropped.
    condition = core::alltrue([for policies in local.tls_policies : core::alltrue([
      for tls in policies : (
        (tls.disabled_protocols != null ? core::length(tls.disabled_protocols) > 0 : false)
        ? core::contains(tls.disabled_protocols, "TLSv1_0") && core::contains(tls.disabled_protocols, "TLSv1_1")
        : tls.policy_type == "Predefined"
        ? tls.policy_name == "AppGwSslPolicy20220101" || tls.policy_name == "AppGwSslPolicy20220101S" || tls.policy_name == "AppGwSslPolicy20170401S"
        : (tls.policy_type == "Custom" || tls.policy_type == "CustomV2") && (tls.min_protocol_version == "TLSv1_2" || tls.min_protocol_version == "TLSv1_3")
      )
    ])])
    error_message = "In ssl_policy, set policy_type to Predefined and policy_name to AppGwSslPolicy20220101, or policy_type to CustomV2 and min_protocol_version to TLSv1_2, so that clients cannot use TLS 1.0 or 1.1."
  }
}

resource_policy "azurerm_application_gateway" "http_only_redirects" {
  enforcement_level = "advisory"

  locals {
    http_listeners = core::toset([for listener in attrs.http_listener : listener.name if listener.protocol == "Http"])
  }

  enforce {
    # A name that is left out is planned as an empty string. core::compact drops that and null.
    condition = core::alltrue([
      for rule in attrs.request_routing_rule : core::length(core::compact([rule.redirect_configuration_name])) > 0
      if core::contains(local.http_listeners, rule.http_listener_name)
    ])
    error_message = "Set protocol to Https on the http_listener, or give its request_routing_rule a redirect_configuration_name, so that no traffic is served in plain text. Ignore this in a test without a certificate, or if every path in the listener's url_path_map redirects."
  }
}

resource_policy "azurerm_web_application_firewall_policy" "blocks_attacks" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::anytrue([for settings in attrs.policy_settings : settings.enabled == true])
    error_message = "Set enabled to true in policy_settings, or the firewall does nothing."
  }

  enforce {
    condition     = core::anytrue([for settings in attrs.policy_settings : settings.mode == "Prevention"])
    error_message = "Set mode to Prevention in policy_settings, so that attacks are blocked and not only logged. Ignore this while you are tuning the rules in Detection mode."
  }
}

resource_policy "azurerm_web_application_firewall_policy" "request_body_inspected" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::anytrue([for settings in attrs.policy_settings : settings.request_body_check == true])
    error_message = "Set request_body_check to true in policy_settings, so that an attack inside a request body is found as well."
  }
}

resource_policy "azurerm_web_application_firewall_policy" "microsoft_default_rule_set" {
  enforcement_level = "advisory"

  enforce {
    condition = core::anytrue(core::flatten([
      for rules in attrs.managed_rules : [for set in rules.managed_rule_set : set.type == "Microsoft_DefaultRuleSet"]
    ]))
    error_message = "In managed_rules, replace the managed_rule_set of type OWASP with one of type Microsoft_DefaultRuleSet and version 2.2, because the OWASP rule sets are legacy."
  }
}

resource_policy "azurerm_web_application_firewall_policy" "bot_rule_set" {
  enforcement_level = "advisory"

  enforce {
    condition = core::anytrue(core::flatten([
      for rules in attrs.managed_rules : [for set in rules.managed_rule_set : set.type == "Microsoft_BotManagerRuleSet"]
    ]))
    error_message = "Give managed_rules a managed_rule_set of type Microsoft_BotManagerRuleSet, so that requests from known bad bots can be blocked."
  }
}
