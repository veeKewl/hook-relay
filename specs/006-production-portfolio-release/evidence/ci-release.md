# Hosted release candidate verification

The current Phase 7 changes are in the working tree. The configured GitHub remote is reachable and public. An immutable commit containing these changes and its hosted Actions run are still required. Existing runs for earlier revisions cannot qualify this candidate.

The candidate must pass the workflow in `.github/workflows/ci.yml`, including both Linux production boot and ingress jobs. Record the commit SHA, Actions run link, per-job results and artifact secret-scan result. The image workflow requires a reviewed commit on `main`, an approved `image-publishing` environment and the explicitly enabled `HOOKRELAY_IMAGE_PUBLISH_ENABLED` variable. Dispatch it manually after authorization to publish the reviewed artifacts. Record the digest of each published image and use those digests for the gated rehearsal.

The local rehearsal rejected an intentionally invalid image and restored the compatible predecessor with its data volumes intact. The read-only release gate tests rejected missing, failed, stale and mismatched evidence. Hosted checks, digest-bound qualification and the full operated rollback matrix remain open.

A local source-only check screened 192 changed text files for private-key, age identity, GitHub token and AWS access-key patterns and found zero matches. This was a limited pattern check. Published image layers and hosted artifacts still require scanning for the exact candidate.
