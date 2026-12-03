locals {
  # Inbound ports, the same three the Oracle security list opens.
  inbound_ports = [
    { name = "ssh", port = 22, priority = 100 },
    { name = "http", port = 80, priority = 110 },
    { name = "https", port = 443, priority = 120 },
  ]
}

resource "azurerm_resource_group" "server" {
  name     = var.name_prefix
  location = var.location
}

resource "azurerm_virtual_network" "server" {
  name                = var.name_prefix
  location            = azurerm_resource_group.server.location
  resource_group_name = azurerm_resource_group.server.name
  address_space       = ["10.12.0.0/16"]
}

resource "azurerm_subnet" "public" {
  name                 = "${var.name_prefix}-public"
  resource_group_name  = azurerm_resource_group.server.name
  virtual_network_name = azurerm_virtual_network.server.name
  address_prefixes     = ["10.12.1.0/24"]
}

# Azure's built-in rules deny every other inbound connection and allow all outbound traffic.
#
# Trivy flags these rules as critical because they accept any address. Both are on purpose:
# - 80 and 443 are the website, so everyone must reach them.
# - 22 takes the GitHub Actions deploy, whose runners use many changing IP ranges.
#   sshd accepts keys only and never root, and the CI key can run only the deploy script.
#trivy:ignore:AZU-0047 trivy:ignore:AZU-0050
resource "azurerm_network_security_group" "public" {
  name                = "${var.name_prefix}-public"
  location            = azurerm_resource_group.server.location
  resource_group_name = azurerm_resource_group.server.name

  dynamic "security_rule" {
    for_each = local.inbound_ports
    content {
      name                       = "allow-${security_rule.value.name}"
      priority                   = security_rule.value.priority
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(security_rule.value.port)
      source_address_prefix      = "*"
      destination_address_prefix = "*"
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "public" {
  subnet_id                 = azurerm_subnet.public.id
  network_security_group_id = azurerm_network_security_group.public.id
}

# A Standard public IP accepts nothing until a security group allows it.
resource "azurerm_public_ip" "apps" {
  name                = "${var.name_prefix}-apps"
  location            = azurerm_resource_group.server.location
  resource_group_name = azurerm_resource_group.server.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_network_interface" "apps" {
  name                = "${var.name_prefix}-apps"
  location            = azurerm_resource_group.server.location
  resource_group_name = azurerm_resource_group.server.name

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.public.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.apps.id
  }
}
