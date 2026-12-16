resource "azurerm_linux_virtual_machine" "apps" {
  name                  = "${var.name_prefix}-apps"
  resource_group_name   = azurerm_resource_group.server.name
  location              = azurerm_resource_group.server.location
  size                  = var.vm_size
  network_interface_ids = [azurerm_network_interface.apps.id]

  # Key-only login. Azure writes the key for the login user; cloud-init gives it sudo
  # (and, with the shared server's file, deploy its docker group).
  admin_username                  = var.admin_username
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = trimspace(var.ssh_public_key)
  }

  custom_data = filebase64("${path.module}/${var.cloud_init_file}")

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = var.os_disk_gb
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = local.ubuntu_sku_by_size[var.vm_size]
    version   = "latest"
  }

  # Keeps the serial log, which shows cloud-init errors when SSH does not answer. Azure does not bill it.
  boot_diagnostics {}

  # The ports are open by the time apply finishes, so the first SSH check works straight away.
  depends_on = [azurerm_subnet_network_security_group_association.public]

  lifecycle {
    # Cloud-init runs only on first boot, and Azure can only apply a new file by rebuilding the VM,
    # which would wipe the database disk. Rebuild on purpose with -replace instead.
    ignore_changes = [custom_data]
  }
}
