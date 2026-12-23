# An Entra resource app with api://<client-id> and version 2 access tokens.
variable "mcp_audience" {
  type = string
  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.mcp_audience))
    error_message = "Set MCP_API_CLIENT_ID to the dedicated API application client ID."
  }
}

variable "cluster_region" { type = string }

provider "azapi" {
  skip_provider_registration = true
}

# Foundry exchanges its own project identity for the token presented to MCP.
resource "azapi_resource" "desk_connection" {
  type                      = "Microsoft.CognitiveServices/accounts/projects/connections@2025-10-01-preview"
  name                      = "desk-pods"
  parent_id                 = azurerm_cognitive_account_project.diagnosis.id
  schema_validation_enabled = false
  body = {
    properties = {
      category      = "RemoteTool"
      authType      = "ProjectManagedIdentity"
      audience      = "api://${var.mcp_audience}"
      target        = "https://${var.prefix}-mcp.${var.cluster_region}.cloudapp.azure.com/mcp"
      isSharedToAll = true
      metadata      = { ApiType = "Azure" }
    }
  }
}
