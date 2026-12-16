locals {
  # The only sizes this module accepts, and the Ubuntu image each one needs.
  # The "p" in B2pls_v2 means an Arm CPU, so it needs the Arm image.
  # B2s_v2 has 8 GB for Relay's k3s and monitoring stack (4.3 GB in use on its old server).
  ubuntu_sku_by_size = {
    Standard_B2pls_v2 = "server-arm64"
    Standard_B2ls_v2  = "server"
    Standard_B2s_v2   = "server"
  }

  # The subscription's "Allowed resource deployment regions" policy, read on 2026-11-30.
  # Plan does not check the policy, so a wrong region would first fail at apply.
  student_regions = ["swedencentral", "norwayeast", "germanywestcentral", "austriaeast", "italynorth"]
}

variable "subscription_id" {
  type        = string
  description = "ID of the Azure for Students subscription (az account show --query id -o tsv). Keep it in the private tfvars."

  validation {
    condition = (
      can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.subscription_id)) &&
      var.subscription_id != "00000000-0000-0000-0000-000000000000"
    )
    error_message = "Set subscription_id to the Azure for Students subscription ID in lowercase, not the example placeholder."
  }
}

variable "location" {
  type        = string
  description = "Azure region. Sweden Central sits next to the Oracle buckets in Stockholm."
  default     = "swedencentral"

  validation {
    condition     = contains(local.student_regions, var.location)
    error_message = "Use a region the Azure for Students subscription allows: swedencentral, norwayeast, germanywestcentral, austriaeast or italynorth."
  }
}

variable "name_prefix" {
  type        = string
  description = "Prefix for the resource group and every resource in it."
  default     = "shared-server"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,30}$", var.name_prefix))
    error_message = "Use 1–31 lowercase letters, digits, or hyphens, starting with a letter."
  }

  # A second VM lives in its own Terraform workspace (Relay: "relay"). The shared server's
  # terraform.tfvars loads in every workspace, so a plan without the project's own var file
  # would otherwise build the shared server again under the wrong state.
  validation {
    condition     = terraform.workspace == "default" || var.name_prefix == terraform.workspace
    error_message = "Outside the default workspace, name_prefix must equal the workspace name. Pass the project's var file, for example -var-file=relay.tfvars."
  }
}

variable "vm_size" {
  type        = string
  description = "VM size: Standard_B2pls_v2 (Arm) or Standard_B2ls_v2 (x86), both 2 vCPUs and 4 GB, or Standard_B2s_v2 (x86, 2 vCPUs, 8 GB)."
  default     = "Standard_B2pls_v2"

  validation {
    condition     = contains(keys(local.ubuntu_sku_by_size), var.vm_size)
    error_message = "Use Standard_B2pls_v2 (Arm), Standard_B2ls_v2 (x86) or Standard_B2s_v2 (x86, 8 GB). Bigger sizes spend the student credit too fast."
  }
}

variable "os_disk_gb" {
  type        = number
  description = "OS disk size in GB. Azure bills Standard SSD in tiers, and 32 GB is the top of the smallest one (E4)."
  default     = 32

  validation {
    condition     = var.os_disk_gb >= 30 && var.os_disk_gb <= 64 && floor(var.os_disk_gb) == var.os_disk_gb
    error_message = "Use a whole number of GB from 30 (the Ubuntu image size) to 64."
  }
}

variable "admin_username" {
  type        = string
  description = "The login user Azure creates with the SSH key. Snap's cloud-init expects deploy; Relay uses its own name because its deploy user may only run releases."
  default     = "deploy"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_-]{0,31}$", var.admin_username)) && !contains(["root", "admin", "administrator"], var.admin_username)
    error_message = "Use 1–32 lowercase letters, digits, hyphens or underscores, starting with a letter. Azure refuses root, admin and administrator."
  }
}

variable "ssh_public_key" {
  type        = string
  description = "Single OpenSSH public key line for the login user."

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa) [A-Za-z0-9+/]+={0,2}( [^\r\n]*)?$", trimspace(var.ssh_public_key)))
    error_message = "Supply the contents of one ssh-ed25519 or ssh-rsa public key, such as an id_ed25519.pub line. Azure accepts no other key types."
  }
}

variable "cloud_init_file" {
  type        = string
  description = "Cloud-init file, relative to this module. The default is the shared server's file, the same one the Oracle VM uses; cloud-init-base.yaml only updates packages, for a project that sets itself up."
  default     = "../cloud-init.yaml"
}
