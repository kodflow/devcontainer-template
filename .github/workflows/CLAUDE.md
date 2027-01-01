<!-- updated: 2027-01-01T00:00:00Z -->
# GitHub Actions Workflows

## Purpose

CI/CD automation for the devcontainer template.

Pull requests go to `develop`; `main` only receives promotions of it
(`scripts/promote.sh` of `kodflow/post-commit`). A push to a ready pull request
to `develop` starts nothing: mark it draft, then ready again. A promotion is not
corrected in place: fix `develop` and run `promote.sh` again, which takes the new
tip.

## Workflows

| File | Description |
|------|-------------|
| `quick.yml` | Pull requests to `develop`: `checks.yml`, summary `ci-develop` |
| `ci.yml` | Promotion to `main`: `checks.yml`, image built without publishing, summary `ci-main` |
| `checks.yml` | Bats tests, feature version gate (against `main`), image files (`check-image.sh`) |
| `docker-images.yml` | Build and push devcontainer images |
| `prune-images.yml` | Daily retention of the images `docker-images.yml` publishes |
| `publish-features.yml` | Publish Dev Container Features as OCI artifacts to GHCR |
| `release.yml` | Create GitHub Release with claude-assets.tar.gz |
| `tests.yml` | Tests and coverage on the push to `main` |

## docker-images.yml (Two-Tier Build)

**Base image** (`devcontainer-base`):
- **Trigger**: Weekly (Sunday 3AM UTC), `[base]` in any commit message of a push to main, manual dispatch
- **Content**: apt, PPA tools, Cloud CLIs, Oh My Zsh (~1.1GB, stable)

**Main image** (`devcontainer-template`):
- **Trigger**: Push to main, daily (4AM UTC), `ktn-linter-release` and `status-line-release`; called by `ci.yml`, without publishing
- **Content**: kubectl, rtk, Claude Code, CodeRabbit (~100MB delta)

- **Registry**: ghcr.io
- **Tags**: latest, date, commit SHA
- **Platforms**: linux/amd64, linux/arm64
- **Cache busting**: scheduled and manual builds pass `CACHE_BUST_DYNAMIC=YYYY-MM-DD`, dispatched ones add the run id

## prune-images.yml

- **Trigger**: Daily 05:30 UTC (after the 04:00 build), manual dispatch (dry run unless `apply`)
- **Scope**: `devcontainer-template` and `devcontainer-base`, template repository only
- **Keeps**: versions < 7 days, `latest`, the 3 most recent tagged builds, and every
  per-platform manifest and attestation they reference (untagged, yet required by the tag)
- **Deletes**: the rest, oldest first, at most 400 per package per run (GitHub throttles deletions)
- **Script**: `.github/scripts/prune-ghcr.sh` (dry run by default, `--apply` to delete)

## publish-features.yml

- **Trigger**: Push to main (features changed), workflow_dispatch
- **Action**: Flattens features, embeds shared utils, publishes as OCI artifacts
- **Registry**: `ghcr.io/kodflow/devcontainer-features/<feature>:v<version>`
- **Uses**: `devcontainers/action@v1`

## release.yml

- **Trigger**: Push to main, workflow_dispatch
- **Action**: Generates `claude-assets.tar.gz` and creates a GitHub Release
- **Tag format**: `vYYYY.MM.DD-<sha7>`
- **Latest**: Always marks as latest release (used by `install.sh`)

## tests.yml

- **Trigger**: Push to main
- **Action**: Runs unit tests for hooks and scripts
- **Uses**: `bats-core/bats-action@4.0.0`

## Conventions

- Use `ubuntu-latest` runners
- Cache Docker layers for speed
- Action SHAs pinned with version comments
- Use GITHUB_TOKEN for authentication
