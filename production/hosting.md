# Hosting decision

OCI Ampere A1 remains the preferred candidate. Oracle's published Always Free allowance checked on 2026-12-11 supports 1,500 OCPU-hours and 9,000 GB-hours per month in the eligible tenancy's home region. A 2 OCPU, 12 GB candidate consumes up to 1,488 OCPU-hours and 8,928 GB-hours in a 31-day month. Capacity and idle reclamation can affect availability. [OCI Always Free terms](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)

| Cost item | Monthly estimate and condition |
| --- | --- |
| Compute | USD 0 within remaining eligible A1 hours and memory hours. Confirm allocation in the owner’s home region. |
| Block storage | USD 0 if the planned 50 GB boot and 50 GB data volumes fit within the aggregate 200 GB eligible allowance. |
| Encrypted off-host backups | USD 0 if retained object size, request count, and restore traffic fit verified limits. Budget against 10 GB Standard and 50,000 monthly API requests until the account rules are verified. Oracle lists 20 GB combined across tiers for the Always Free-only account state. |
| Internet network | USD 0 within the published first 10 TB per month egress allowance. Verify the required regional address, gateway and network resources in the owner’s console. |
| DNS and certificates | USD 0 with two owner-controlled free hostnames and public ACME certificates. Verify DNS control and renewal. |
| Image registry | GitHub currently lists free Container registry image storage and bandwidth. Recheck policy and the account before image publication. |
| Total | Conditional USD 0/month. An actual tenancy, allocation, bill and backup failure domain have no live verification yet. |

[OCI network pricing](https://www.oracle.com/cloud/networking/virtual-cloud-network/pricing/) · [GitHub Packages billing](https://docs.github.com/en/billing/concepts/product-billing/github-packages)

The steady [Compose configuration](compose.yaml) sets 2.10 aggregate CPU cores and 7 GiB of container memory limits. CPU limits are independent ceilings, so the 2-OCPU A1 must qualify under measured simultaneous load. The one-shot migration adds up to 0.5 CPU and 1 GiB and should run during the gated rollout. The [local performance record](../specs/006-production-portfolio-release/evidence/performance.md) verifies the workload on ARM64 Docker Desktop. Repeat it on the eligible Linux VM with representative history and record CPU, memory, disk and connection headroom. Confirm the real data mount, backup restore, and outbound policy before public exposure. Follow the [manual deployment guide](README.md) only with owner authorization.

OCI’s eligible AMD micro shape provides 1 GB memory per instance, below the starting Compose budget. If A1 capacity is unavailable, use an owner-approved Linux host that can pass the same gates or retain the local release candidate. An alternative paid VM requires separate approval and a dated cost and capacity review.

## Account and resource checklist

Create an [Oracle Cloud Free Tier tenancy](https://www.oracle.com/cloud/free/) or use an existing one. Check the home region and the remaining compute and storage allowances in the console. Share the region and eligible-shape availability, without sending credentials or payment information. An account verification step can require a temporary card authorization. [Oracle Free Tier FAQ](https://www.oracle.com/cloud/free/faq/)

After explicit authorization and an approved estimate, the proposed resources are:

- One Ubuntu LTS ARM64 VM of shape `VM.Standard.A1.Flex`, 2 OCPUs and 12 GB RAM, with a 50 GB boot disk and a 50 GB mounted data volume. Verify the shape, OS image, block volumes and public IPv4 line items before creation.
- One private Standard Object Storage bucket as the independent backup target. Grant the backup process scoped write permissions, and give a separate restore identity read access. Keep the age private key off the VM. Test restoration into a fresh isolated project while treating the source host as unavailable.
- Two controlled DNS names for the demo and ingestion. Free DNS subdomains and ACME certificates are sufficient. Leave public application routes gated during the live rehearsal. Use a separate authorized SSH key for private operator access.

The live gate also requires an approved HTTPS test receiver and a verified signed synthetic delivery. Provide authorization before any cloud resource creation, then separate approval for public exposure.

Google Cloud's no-expiry Compute Engine allowance is one `e2-micro` and up to 30 GB standard persistent disk in eligible regions. It falls below this stack's tested resource envelope. Its external IPv4 pricing must also be considered. An existing owner-controlled Linux machine is a fallback if it can meet the same operational and network checks with an independent backup target. [Google Cloud Free Tier](https://docs.cloud.google.com/free/docs/free-cloud-features) · [Google network pricing](https://cloud.google.com/vpc/network-pricing)
