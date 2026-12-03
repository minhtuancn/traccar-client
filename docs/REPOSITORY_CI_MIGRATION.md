# ZalGPS repository identity and CI transition — 2026-12-03

## Verified repository inventory

| Product | Existing canonical repository | Target display/repository name |
| --- | --- | --- |
| Client | minhtuancn/traccar-client | ZalGPS-client |
| Server | vietkeynet/ZalGPS-server | ZalGPS-server (unchanged) |
| SDK | minhtuancn/traccar-client-sdk | ZalGPS-client-sdk |

All three are public GitHub forks of Traccar, with ADMIN access and
Actions enabled. Descriptions, homepage documentation links and topics
updated to ZalGPS. Repository names, owners, default branches and
visibility unchanged pending compatibility review. Keep original
license, notices and upstream attribution.

## Rename / private transition gates

GitHub public forks cannot independently become private. Prefer
non-destructive fork-network detachment (if eligible) or a separately
authorized standalone private repository. Do not delete the originals,
recreate names, transfer ownership or mirror secrets. Preserve branch,
tag, issue/PR, release and CI evidence; a git mirror alone does not copy
Actions secrets, issue/PR metadata, artifacts or release assets.
Private migration cannot retract public clones or historical disclosures.

Rename impacts are more than Git URL redirects:
- Client workflow build.yml hardcodes repository identity for the signed
  upgrade lab, GH_REPO and artifact API lookup.
- Dart update_manifest.dart, Android UpdateInstaller.kt, generator and
  associated tests pin the legacy GitHub release URL. Existing signed
  APK bytes cannot be edited. Verify actual update behavior through
  redirects; do not assume it. Preserve published releases and update
  catalog; never expose access tokens in clients.
- SDK .gitmodules URL and gitlink checkout, integration tests, iOS
  dependency strategy and upstream attribution must stay reproducible.
  A private SDK requires separately scoped checkout credentials; repo
  GITHUB_TOKEN does not automatically grant another private repo access.
- Server Go module import path, artifact publishing workflow repo guard,
  external consumers and Coolify deployment references require review
  if changed. Existing Server name already matches product.
- Update all active automation prompts, runner workspaces, OMP handoff,
  origin URLs, webhooks/deploy keys, artifact pins and runbooks after
  approved transition. Preserve historical evidence identifiers and
  do not reuse legacy namespace while signed APKs depend on it.

Before rename: finish active exact-SHA CI, inventory dependencies and
back up refs/evidence; introduce and test a stable signed HTTPS release
catalog or compatible legacy URL path before any cutover. Verify old
signed beta updates on an authorized emulator/test device. After rename,
check PR/CI visibility and permission, recursive submodule checkout,
artifact retrieval, signing identity, both upgrade pairs and rollback.
Do not rebuild or overwrite beta.7/8.

## CI operating model

Public: existing standard hosted Linux/macOS workflows; private:
included compute/storage allowance depends on owner plan, excess usage
may be billed; budget and permissions must be checked first.
Prefer dedicated self-hosted Linux for Go/Flutter analyze/tests and
web checks, only if runner resource, storage and trust isolation pass.
Android emulator requires KVM and validated capacity; signing remains
isolated with repository secrets and original certificate. iOS build
requires macOS/Xcode; retain hosted macOS selectively unless an
authorized compatible Mac runner exists. Do not dispatch production
release workflow. Never run untrusted public PR code on privileged
self-hosted infrastructure. Keep shared500 for source/evidence; no NVMe512.
Use path filters/concurrency only after preserving required gate coverage.

References: GitHub Docs — [fork visibility](https://docs.github.com/en/pull-requests/reference/forks),
[detaching forks](https://docs.github.com/en/pull-requests/how-tos/work-with-forks/detaching-a-fork),
[renaming](https://docs.github.com/en/repositories/creating-and-managing-repositories/renaming-a-repository),
[Actions billing](https://docs.github.com/en/actions/concepts/billing-and-usage).

## Transition preparation checkpoint

Client canonical GitHub repository ID 1373792897; server 1473958984;
SDK 1373820526. All currently have no repository-level self-hosted runner.
Client upgrade CI now gates the same numeric repository identity rather
than the mutable owner/name and resolves the current GH_REPO from GitHub
context. Historical run/artifact IDs and checksum/signature checks are
unchanged. A new standalone repo would require a separately reviewed ID
and explicit cross-repo artifact access; do not weaken the guard.
Hosted CI acceptance pending. Existing APK release endpoint unchanged.

GitHub self-service Leave fork network is permanent and may lose PRs,
issues, watchers and other metadata even if eligible. Prefer a
support-assisted preservation assessment before detaching; do not use
self-service or delete/recreate for repositories with required history.
Private local inventory stores ref/PR/release indexes, settings and secret
names only; it is NOT a full metadata or git/asset backup. Keep original
repositories and verified APKs intact. No runner registration or billing
change until isolated runner and actual quota are confirmed.
