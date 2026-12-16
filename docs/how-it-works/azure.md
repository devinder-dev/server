# The Azure fallback

Since 28 November 2026, Oracle has answered every request for an A1 VM in Stockholm with "Out of host capacity". That means Oracle's Arm machines in the region are full, not that the account is wrong. On 8 December, Oracle's capacity report still showed no room for any A1 size, from 2 OCPUs and 12 GB down to 1 OCPU and 4 GB. The `azure/` module creates the same kind of VM in Azure, paid for by the Azure for Students credit. The two Oracle buckets, their app users and their S3 keys stay where they are, and the VM reaches them over the internet as before.

```text
Mac -> Terraform (azure/) -> Azure for Students subscription
                              `-- resource group shared-server (Sweden Central)
                                  |-- virtual network -> public subnet -> security group (22, 80, 443)
                                  `-- apps VM (B2pls v2, Arm) + static public IP -> cloud-init.yaml

Browser -> public IP -> security group -> Ubuntu / Docker -> Traefik
Snap on the VM -> S3 API -> Oracle photos and backups buckets (unchanged)
```

## What Terraform creates

| Azure piece | Oracle piece it replaces | What it is |
| --- | --- | --- |
| Resource group `shared-server` | Compartment | A folder for every resource below. Deleting it deletes them all. |
| Virtual network `10.12.0.0/16` and subnet `10.12.1.0/24` | VCN and subnet | The private network the VM sits in. Azure routes it to the internet without a separate gateway. |
| Network security group | Security list | The cloud firewall. It allows new inbound TCP on 22, 80 and 443. Azure's built-in rules deny all other inbound traffic and allow outbound traffic. |
| Standard static public IP | VM public IP | The internet address DuckDNS points at. A Standard address accepts nothing until a security group allows it, and it stays the same across reboots. `terraform destroy` releases it: the next apply gets a new address, and DuckDNS follows once `/etc/duckdns.env` is back. |
| `shared-server-apps` VM | `shared-server-apps` A1 VM | Ubuntu 24.04 LTS for Arm from Canonical, with a 32 GB Standard SSD. |

The VM boots with the same `cloud-init.yaml` as the Oracle VM. Azure writes the SSH public key for `deploy` instead of Oracle's metadata, and cloud-init gives `deploy` the Docker group and sudo. Azure's Ubuntu image has no catch-all iptables reject, so the port-opening step exits early, as it does on Multipass. Password login is off in both the Azure settings and the sshd settings.

**Why SSH accepts any address.** The deploy from GitHub Actions connects over SSH, and GitHub's runners use many IP ranges that change, so the rule can't list them. sshd accepts keys only and never root, and the CI key can run only the deploy script (`command=` and `restrict` in `authorized_keys`). Bots try passwords on port 22 all day, and every attempt fails. Trivy, the configuration scanner in CI, flags this rule and the open web ports as critical, so `network.tf` carries a written exception for exactly those two checks. The Oracle security list opens the same three ports, but Trivy has no check for Oracle, so it says nothing there.

**Boot diagnostics** keeps the VM's serial log, which shows cloud-init errors when SSH does not answer: `az vm boot-diagnostics get-boot-log -g shared-server -n shared-server-apps`. Azure doesn't bill the managed storage for it.

Two guards run at plan time. The size must be `Standard_B2pls_v2` (Arm), `Standard_B2ls_v2` (x86) or `Standard_B2s_v2` (x86 with 8 GB, for [Relay](#relays-vm)), so a typo can't spend the credit on a big VM. The region must be one the subscription's "Allowed resource deployment regions" policy lists, because Azure only checks the policy at apply. The module makes exactly one VM per Terraform workspace.

Terraform registers only the two Azure services it uses, Compute and Network. The `subscription_id` in the private `terraform.tfvars` pins every call to the student subscription, whatever the Azure CLI's default is.

## The student credit

Azure for Students gives $100 of credit for 12 months without a card. When the credit or the 12 months run out, Azure decommissions the resources. With no card on file, nothing is charged. Prices are Sweden Central list prices read on 30 November 2026, for a 730-hour month:

| Item | Price | Per month |
| --- | --- | --- |
| VM `Standard_B2pls_v2` (Linux) | $0.0344 an hour | $25.11 |
| Standard static public IPv4 | $0.005 an hour | $3.65 |
| 32 GB Standard SSD (E4) | $2.40 a month, plus a few cents of disk operations | $2.40 |
| Outbound internet traffic | First 100 GB a month free | $0 for a demo |
| **Total while running** | about $1.03 a day | **about $31** |

A one-week proof costs about $7. Running non-stop, the credit lasts about three months. After `terraform destroy` only `NetworkWatcherRG` is left, which Azure creates by itself and doesn't bill, so a parked server costs $0. The x86 size `Standard_B2ls_v2` costs $0.0432 an hour, which makes the total about $38 a month.

**B-series** VMs are burstable. A B2pls v2 runs steadily at 30% of its 2 vCPUs and saves the unused time as **CPU credits**: one credit is one vCPU at full speed for one minute. It starts with 60, earns 36 an hour and keeps at most 864. At full speed on both vCPUs it spends 120 an hour. A new VM can burst for about 40 minutes. After a quiet day it can burst for about 10 hours. Run load tests after the VM has been up for a day, and read the result with the CPU limit in mind.

[Azure for Students FAQ](https://azure.microsoft.com/free/students/) · [Bpsv2 sizes](https://learn.microsoft.com/azure/virtual-machines/sizes/general-purpose/bpsv2-series) · [Azure retail prices](https://prices.azure.com/api/retail/prices) · [Boot diagnostics](https://learn.microsoft.com/azure/virtual-machines/boot-diagnostics)

## Create, check and park

Log in once with `az login` and pick the Azure for Students subscription. Copy `azure/terraform.tfvars.example` to `azure/terraform.tfvars`, then set the subscription ID from `az account show --query id -o tsv` and the public key line from `~/.ssh/id_ed25519.pub`.

```sh
cd azure
terraform init
terraform plan            # 8 to add the first time
terraform apply
terraform output -json public_ips
```

Cloud-init needs a few minutes after apply. Then `ssh deploy@<public IP>` works with the matching private key, and the go-live steps continue in Snap's [deployment runbook](https://github.com/devinder-dev/snap/blob/main/docs/deployment.md).

Cloud-init runs only on the first boot, and Azure can apply a new cloud-init file only by rebuilding the VM. Terraform therefore ignores later edits to the file. To rebuild on purpose, run `terraform apply -replace=azurerm_linux_virtual_machine.apps`. That wipes the VM's disk, so restore the database from the Oracle backups bucket afterwards.

To park, first follow the Park steps in Snap's runbook: they stop writes, take and test a final backup, save the private files and clear the DuckDNS record. Then run `terraform destroy`, which removes the resource group and its 8 resources, including the disk, the public IP and the SSH host keys, and the credit stops going down. The Oracle buckets aren't part of this module and stay as they are. To bring the server back, run `terraform apply`. The VM gets a new IP and new host keys: DuckDNS updates itself once its settings file is back, while the Mac's `known_hosts` and Snap's `DEPLOY_KNOWN_HOSTS` need the new key. Then restore from the latest backup.

## Relay's VM

Relay moved here from its old VPS in December 2026, when that subscription ended. It runs k3s with Prometheus, Grafana and Loki, which used 4.3 GB of memory on the old server, so it gets the 8 GB x86 size. Relay's images are built for x86 only. The same module builds it in a second Terraform **workspace**, `relay`. A workspace is a separate state file for the same code, so Relay's resource group `relay` and the shared server's `shared-server` never share a plan, and the shared server's defaults stay as they are.

| Setting | Shared server (default workspace) | Relay (workspace `relay`) |
| --- | --- | --- |
| `vm_size` | `Standard_B2pls_v2` | `Standard_B2s_v2`: x86, 2 vCPUs, 8 GB |
| `os_disk_gb` | 32 | 64 |
| `admin_username` | `deploy` | `devinder`. Relay's own `deploy` user may only start a release (a forced command), so the login is a different user |
| `cloud_init_file` | `../cloud-init.yaml` | `cloud-init-base.yaml`: no passwords, no root login, package updates. Relay's runbook does the rest |

Copy `azure/relay.tfvars.example` to `azure/relay.tfvars` and fill it in like the shared server's file. Then:

```sh
cd azure
terraform workspace new relay        # the first time; afterwards: terraform workspace select relay
terraform plan -var-file=relay.tfvars
terraform apply -var-file=relay.tfvars
```

The shared server's `terraform.tfvars` loads in every workspace. A plan in `relay` that forgets `-var-file=relay.tfvars` would therefore try to build the shared server under Relay's state. A guard stops it: outside the default workspace, `name_prefix` must equal the workspace name. The same guard makes `terraform test` fail while `relay` is selected, because the tests use the shared server's values. Run the tests in the default workspace, as CI does, and switch back with `terraform workspace select default` after working on Relay.

Before the first `ssh`, compare the host key with the one cloud-init printed at boot: `az vm boot-diagnostics get-boot-log -g relay -n relay-apps`, the ED25519 line between `BEGIN SSH HOST KEY FINGERPRINTS` and `END`. The log comes back as one long line with escaped line breaks, so split it before searching, or the first `SHA256:` found can belong to another key type.

**Checking ports from outside.** On Azure a port that nothing listens on doesn't answer at all, the same as a blocked one. No "connection refused" comes back, so a refused-or-timeout test can't tell them apart. Prove a port is open with a real listener, and prove a port is blocked while something listens on it inside.

Sweden Central list prices, read on 16 December 2026:

| Item | Price | Per month |
| --- | --- | --- |
| VM `Standard_B2s_v2` (Linux) | $0.0864 an hour | $63.07 |
| Standard static public IPv4 | $0.005 an hour | $3.65 |
| 64 GB Standard SSD (E6) | $4.80 a month | $4.80 |
| **Total while running** | about $2.35 a day | **about $71.50** |

The rest of the student credit lasts about six weeks with Relay running non-stop, so it runs while it's being shown and is parked between times. A B2s v2 runs steadily at 40% of its 2 vCPUs, starts with 60 CPU credits, earns 48 an hour and keeps at most 1,152. Both vCPUs at full speed spend 120 an hour. On the old server Relay averaged 0.26 cores, about 13% of this VM.

To park Relay, first take and check a final backup with Relay's own runbook. The data lives in its S3 bucket, not on this disk. Then run `terraform destroy -var-file=relay.tfvars` in the `relay` workspace.

[Bsv2 sizes](https://learn.microsoft.com/azure/virtual-machines/sizes/general-purpose/bsv2-series) · [Terraform workspaces](https://developer.hashicorp.com/terraform/language/state/workspaces)
