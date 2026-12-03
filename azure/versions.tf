terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.15.0"
    }
  }
}

provider "azurerm" {
  features {}

  # Every call goes to the student subscription, whatever the Azure CLI's default is.
  subscription_id = var.subscription_id

  # Version 5 registers no services by default. These two are the only ones this module uses.
  resource_providers_to_register = ["Microsoft.Compute", "Microsoft.Network"]
}
