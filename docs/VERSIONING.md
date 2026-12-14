# Versioning and releases

Nex publishes `nex_core`, `nex_base` and `nex_new` with the same version, even when a package has no changes. The [root VERSION file](../VERSION) records the package version. See [unreleased changes](../CHANGELOG.md) for work available only on `main`.

## Release checklist

1. Update changelogs before changing the framework. For release, replace the first heading under the title in `CHANGELOG.md`, `framework/CHANGELOG.md` and `installer/CHANGELOG.md` with the same dated entry, using the format `## [Nex X.Y.Z] - YYYY-MM-DD`.
2. Set the root `VERSION` and the `VERSION` and `mix.exs` files in `framework/`, `nex_base/` and `installer/` to the new version. Document migration steps for breaking changes.
3. From the repository root, run `bash scripts/test-packages.sh` to test locally packaged starters. Run `bash scripts/test-git-install.sh` to verify both starters against a local Git snapshot. Run `bash scripts/publish_hex.sh --check` to verify archives, generated Git dependency settings and version availability on Hex without uploading. This check expects a fresh version and dated changelogs.
4. Commit the verified release. From a clean `main`, an authorized maintainer runs `bash scripts/publish_hex.sh`. It repeats the checks and uploads `nex_core`, then `nex_base`, then `nex_new`.
5. If publication stops, check all three versions on Hex before retrying. Never overwrite a release. If any upload succeeded, prepare a new synchronized version.

## Git installations

The LiveView generator is installed from `main` with `mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer`. It generates Git dependencies for `nex_core` and, for SaaS, `nex_base`. Each uses its own sparse directory. Third-party packages still come from Hex. Commit each application's `mix.lock` so that a build uses the reviewed revisions. Updating the installer changes future projects. Update existing dependencies explicitly with `mix deps.update nex_core` or `mix deps.update nex_core nex_base`.

The Hex 0.5.1 generator targets HTMX. The package release checklist above is separate from installing the LiveView generator from Git.

## Local development

Examples and the website use local path dependencies. To test a checkout in a generated app, pass `--local /path/to/nex` to `mix nex.new`. Contributors can also run `bash scripts/install_dev.sh my_app --path ..` from the repository root to build a temporary installer and use that checkout. Keep the source available during development and builds.
