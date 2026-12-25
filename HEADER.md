<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Application Gateway Firewall

Azure Application Gateway v2 with its Web Application Firewall policy in one module: WAF_v2 with a
Prevention-mode policy on the Microsoft Default Rule Set by default.

[![CI](https://github.com/libre-devops/terraform-azurerm-agfw/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-agfw/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-agfw?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-agfw/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-agfw)](./LICENSE)

---

## Overview

One Application Gateway v2 per module call, firewalled by default. The gateway and its
`azurerm_web_application_firewall_policy` ship together because a WAF_v2 gateway without a policy
inspects nothing; `sku.tier = "Standard_v2"` and bring-your-own `firewall_policy_id` are both a
line away.

What the module adds over the bare resources:

- **Secure defaults**: WAF_v2 with an auto-created, auto-associated WAF policy (Prevention mode,
  Microsoft Default Rule Set 2.1 plus Bot Manager 1.1, request body inspection), a TLS 1.2 floor
  via the predefined `AppGwSslPolicy20220101` policy, zone-redundant, autoscaling, HTTP/2 on. The
  retired v1 tiers are rejected.
- **Keys, not names**: listeners, pools, settings, probes, rules, redirects, rewrites, and path
  maps are maps cross-referenced by key (`backend_pool_key`, `probe_key`, `listener_key`, ...), so
  renames happen in one place.
- **Derived plumbing**: `frontend_port` blocks are generated from the listeners' ports, and routing
  rule priorities are auto-assigned in key order when not set (explicit priorities win and are
  validated unique).
- **Plan-time truth**: Https listeners must name a certificate, private listeners need the private
  frontend, Basic rules target a backend or a redirect but never both, and `check` blocks warn on
  plain-HTTP listeners, Detection-mode policies, and WAF_v2 without a policy.

The public frontend takes a public ip by id (compose the
[`public-ip`](https://registry.terraform.io/modules/libre-devops/public-ip/azurerm/latest) module);
an optional private frontend pins a static address on the gateway's dedicated subnet. The resource
group is passed by id and parsed.

Azure takes only a user-assigned identity on an Application Gateway, so the gateway has no
identity unless `identity = { type = "UserAssigned", identity_ids = [...] }` is set; one is
required to read Key Vault certificates through `key_vault_secret_id`. `SystemAssigned` is refused
at plan.

## Usage

```hcl
module "agfw" {
  source  = "libre-devops/agfw/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  name                 = "agw-ldo-uks-prd-001"
  gateway_subnet_id    = module.network.subnet_ids["snet-agw-vnet-ldo-uks-prd-001"]
  public_ip_address_id = module.public_ip.public_ip_ids["pip-ldo-uks-prd-001"]

  waf_policy = { name = "waf-ldo-uks-prd-001" }

  backend_pools = { "app" = { ip_addresses = ["10.0.2.10"] } }

  backend_http_settings = {
    "app-https" = { probe_key = "app-health" }
  }

  probes = {
    "app-health" = { protocol = "Https", path = "/healthz" }
  }

  ssl_certificates = {
    "wildcard" = { key_vault_secret_id = module.keyvault.certificate_secret_ids["wildcard"] }
  }

  listeners = {
    "web-https" = { port = 443, protocol = "Https", ssl_certificate_key = "wildcard" }
  }

  request_routing_rules = {
    "web" = {
      listener_key              = "web-https"
      backend_pool_key          = "app"
      backend_http_settings_key = "app-https"
    }
  }
}
```

## Upgrading from 5.0.x to 5.1.0

The gateway identity takes the same input shape as every other libre-devops module. Nothing
changes for a gateway that leaves `identity` unset: it still has no identity, and the plan shows no
change to it.

- `identity.type` is now required when `identity` is set; it no longer defaults to
  `UserAssigned`. A gateway that set only `identity_ids` keeps its identity with:

  ```hcl
  identity = { type = "UserAssigned", identity_ids = [module.identity.ids["id-ldo-uks-prd-001"]] }
  ```

- `identity = { type = "None" }` is accepted and means no identity, the same as leaving it unset.
- 5.1.0 checks at plan time what Azure refused at apply: `identity.type` must be `None` or
  `UserAssigned`, and `identity_ids` is required for `UserAssigned` and not allowed for `None`.

## Upgrading from 4.x

Version 5 of this module requires azurerm `>= 5.0.0, < 6.0.0`. azurerm 5 registers no resource
providers by default, so the calling stack's provider block should list what it needs, for example
`resource_providers_to_register = ["Microsoft.Network"]`.

azurerm 5 removed the gateway's v1-style `authentication_certificate`, both the top-level block and
the one inside `backend_http_settings`. The module's `authentication_certificates` input and
`backend_http_settings[*].authentication_certificate_names` are still declared, but only to fail the
plan with a message when set, rather than quietly planning the certificates away. v2 gateways
validate backends with trusted root certificates: use `trusted_root_certificates` and
`backend_http_settings[*].trusted_root_certificate_names`.

azurerm 5 also gives the WAF policy's `policy_settings.file_upload_enforcement` a default of `true`
where 4.x left it to Azure. Azure's own default is `true`, so the module still leaves it unset by
default; a policy that has file upload enforcement off must now set
`waf_policy.policy_settings.file_upload_enforcement = false`, or the plan turns it on.

## Examples

- [`examples/minimal`](./examples/minimal) - a WAF_v2 gateway with the module defaults and a
  single pool, setting, listener, and rule.
- [`examples/complete`](./examples/complete) - the full certificate-free surface: private
  frontend, custom probes, connection draining, rewrite sets, redirects, path-based routing, and a
  tuned WAF policy (overrides, exclusions, rate limiting, geo blocking, log scrubbing).

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `firewall_tier` | `azurerm_application_gateway` | Set name and tier to WAF_v2 in sku, and `firewall_policy_id` to a firewall policy, which Azure requires in that tier, so that a web application firewall can inspect the requests. Ignore this if another firewall, such as Azure Front Door's, already does. |
| `tls_1_2_or_later` | `azurerm_application_gateway` | In `ssl_policy`, set `policy_type` to Predefined and `policy_name` to AppGwSslPolicy20220101, or `policy_type` to CustomV2 and `min_protocol_version` to TLSv1_2, so that clients cannot use TLS 1.0 or 1.1. |
| `http_only_redirects` | `azurerm_application_gateway` | Set protocol to Https on the `http_listener`, or give its `request_routing_rule` a `redirect_configuration_name`, so that no traffic is served in plain text. Ignore this in a test without a certificate, or if every path in the listener's `url_path_map` redirects. |
| `blocks_attacks` | `azurerm_web_application_firewall_policy` | Set enabled to true in `policy_settings`, or the firewall does nothing. Set mode to Prevention in `policy_settings`, so that attacks are blocked and not only logged. Ignore this while you are tuning the rules in Detection mode. |
| `request_body_inspected` | `azurerm_web_application_firewall_policy` | Set `request_body_check` to true in `policy_settings`, so that an attack inside a request body is found as well. |
| `microsoft_default_rule_set` | `azurerm_web_application_firewall_policy` | In `managed_rules`, replace the `managed_rule_set` of type OWASP with one of type Microsoft_DefaultRuleSet and version 2.2, because the OWASP rule sets are legacy. |
| `bot_rule_set` | `azurerm_web_application_firewall_policy` | Give `managed_rules` a `managed_rule_set` of type Microsoft_BotManagerRuleSet, so that requests from known bad bots can be blocked. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
