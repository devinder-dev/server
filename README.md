# Shared server

This repository describes the Oracle Cloud VM that will host Snap first. Terraform defines the cloud resources, cloud-init sets up Ubuntu on first boot, and Traefik routes HTTPS to project containers.

While Oracle has no free Arm capacity in Stockholm, `azure/` creates the same VM in Azure for Students instead. The Oracle buckets stay in `terraform/` either way.

## Free-only rule

Use Oracle Always Free in the tenancy's home region, and check the available quota in Oracle before applying, including resources outside this repository. The starting VM uses 1 of 2 OCPUs, 4 of 12 GB RAM, and 50 of 200 GB block storage. The two private buckets share the tenancy's free Object Storage and 50,000 monthly requests. Keep those limits during the trial too.

The tenancy may be upgraded to Pay As You Go, which puts a card on file. Oracle doesn't promise it, but paid tenancies are widely reported to get Arm capacity more easily. The upgrade changes what happens past a limit: a free tenancy refuses, a paid one charges the card. So everything still stays inside Always Free, Terraform rejects VM totals above the free limits, and a budget emails at the first unit of real spend (1 SEK on this tenancy). See [The free limits](docs/how-it-works/server.md#the-free-limits).

The Azure fallback is the one exception. It spends the Azure for Students credit ($100 for 12 months, no card), so it can't charge money. It runs the shared server's small VM at about $31 a month and, since December 2026, Relay's 8 GB VM at about $72 a month (the `relay` workspace). `terraform destroy` parks either one at $0.

The Oracle API signing key and the S3 customer secret key are created by hand. The S3 key belongs to the photos app user that Terraform creates, which may only create, read, and delete objects in the photos bucket. Keep the signing key in the local OCI configuration, the customer secret key in the application environment, and Terraform state local. The repository tracks the provider lock file.

## How it works

- [The server](docs/how-it-works/server.md) covers Terraform, first boot, network rules, quota, and private storage.
- [The edge](docs/how-it-works/edge.md) shows how Traefik routes traffic and how a project joins it.
- [The Azure fallback](docs/how-it-works/azure.md) covers the Azure VM, the student credit, and how to park it.
