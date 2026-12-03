output "public_ips" {
  description = "Public IPv4 address by VM name, the same shape as the Oracle module's output."
  value       = { apps = azurerm_public_ip.apps.ip_address }
}

output "vm_size" {
  description = "The size the VM runs at, for the credit maths in the docs."
  value       = azurerm_linux_virtual_machine.apps.size
}
