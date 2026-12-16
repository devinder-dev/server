mock_provider "azurerm" {}

variables {
  subscription_id = "0000aaaa-1111-4222-8333-444455556666"
  # The provider decodes the key even in a mocked plan, so this is a real public key.
  # Its private half was deleted right after it was made.
  ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICwAJ3nBrStiRTPiEMoTTc7tBWuVUQ/zzFHyzxnwEG9H zzt@test"
}

run "default_is_one_small_arm_vm_in_sweden" {
  command = plan

  assert {
    condition = (
      azurerm_linux_virtual_machine.apps.size == "Standard_B2pls_v2" &&
      azurerm_linux_virtual_machine.apps.source_image_reference[0].sku == "server-arm64" &&
      azurerm_resource_group.server.location == "swedencentral"
    )
    error_message = "The default must be one B2pls_v2 VM with the Arm Ubuntu image in Sweden Central."
  }

  assert {
    condition = (
      azurerm_linux_virtual_machine.apps.source_image_reference[0].publisher == "Canonical" &&
      azurerm_linux_virtual_machine.apps.source_image_reference[0].offer == "ubuntu-24_04-lts"
    )
    error_message = "The VM must run Canonical's Ubuntu 24.04 LTS image."
  }

  assert {
    condition = (
      azurerm_linux_virtual_machine.apps.os_disk[0].storage_account_type == "StandardSSD_LRS" &&
      azurerm_linux_virtual_machine.apps.os_disk[0].disk_size_gb == 32
    )
    error_message = "The OS disk must be a 32 GB Standard SSD, the smallest billing tier."
  }
}

run "login_is_deploy_with_a_key_only" {
  command = plan

  assert {
    condition = (
      azurerm_linux_virtual_machine.apps.admin_username == "deploy" &&
      azurerm_linux_virtual_machine.apps.disable_password_authentication == true &&
      length(azurerm_linux_virtual_machine.apps.admin_ssh_key) == 1 &&
      one(azurerm_linux_virtual_machine.apps.admin_ssh_key).username == "deploy"
    )
    error_message = "Login must be the deploy user with one SSH key and no password."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.apps.custom_data == filebase64("${path.module}/../cloud-init.yaml")
    error_message = "The VM must boot with the same cloud-init file as the Oracle VM."
  }
}

run "only_ssh_and_web_ports_are_open" {
  command = plan

  assert {
    condition = (
      toset([for rule in azurerm_network_security_group.public.security_rule : rule.destination_port_range]) == toset(["22", "80", "443"]) &&
      alltrue([for rule in azurerm_network_security_group.public.security_rule : rule.direction == "Inbound" && rule.access == "Allow" && rule.protocol == "Tcp"])
    )
    error_message = "The security group must allow inbound TCP on 22, 80 and 443 and nothing else."
  }

  assert {
    condition     = azurerm_public_ip.apps.sku == "Standard" && azurerm_public_ip.apps.allocation_method == "Static"
    error_message = "The public IP must be a static Standard address, so DuckDNS and DNS keep pointing at it."
  }
}

run "x86_size_uses_the_x86_image" {
  command = plan

  variables {
    vm_size = "Standard_B2ls_v2"
  }

  assert {
    condition     = azurerm_linux_virtual_machine.apps.source_image_reference[0].sku == "server"
    error_message = "B2ls_v2 is an x86 size and needs the x86 Ubuntu image."
  }
}

run "relay_vm_is_x86_8gb_with_its_own_login_and_base_boot" {
  command = plan

  variables {
    name_prefix     = "relay"
    vm_size         = "Standard_B2s_v2"
    os_disk_gb      = 64
    admin_username  = "devinder"
    cloud_init_file = "cloud-init-base.yaml"
  }

  assert {
    condition = (
      azurerm_linux_virtual_machine.apps.size == "Standard_B2s_v2" &&
      azurerm_linux_virtual_machine.apps.source_image_reference[0].sku == "server" &&
      azurerm_linux_virtual_machine.apps.os_disk[0].disk_size_gb == 64 &&
      azurerm_resource_group.server.name == "relay"
    )
    error_message = "Relay's VM must be a B2s_v2 with the x86 image and a 64 GB disk in its own resource group."
  }

  assert {
    condition = (
      azurerm_linux_virtual_machine.apps.admin_username == "devinder" &&
      one(azurerm_linux_virtual_machine.apps.admin_ssh_key).username == "devinder" &&
      azurerm_linux_virtual_machine.apps.disable_password_authentication == true
    )
    error_message = "Relay's login must be devinder with the SSH key only."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.apps.custom_data == filebase64("${path.module}/cloud-init-base.yaml")
    error_message = "Relay's VM must boot with the base cloud-init file."
  }
}

run "root_login_name_is_refused" {
  command = plan

  variables {
    admin_username = "root"
  }

  expect_failures = [var.admin_username]
}

run "bigger_size_is_refused" {
  command = plan

  variables {
    vm_size = "Standard_D4s_v5"
  }

  expect_failures = [var.vm_size]
}

run "placeholder_subscription_is_refused" {
  command = plan

  variables {
    subscription_id = "00000000-0000-0000-0000-000000000000"
  }

  expect_failures = [var.subscription_id]
}

run "region_outside_the_student_policy_is_refused" {
  command = plan

  variables {
    location = "westeurope"
  }

  expect_failures = [var.location]
}

run "placeholder_ssh_key_is_refused" {
  command = plan

  variables {
    ssh_public_key = "ssh-ed25519 REPLACE_WITH_PUBLIC_KEY_CONTENT"
  }

  expect_failures = [var.ssh_public_key]
}
