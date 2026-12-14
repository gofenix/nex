# Versioning and releases

Nex publishes `nex_core`, `nex_base` and `nex_new` with the same version, even when a package has no changes. The [root VERSION file](../VERSION) records the package version. See [unreleased changes](../CHANGELOG.md) for work available only on `main`.

## Release checklist

1. Update changelogs before changing the framework. For release, replace the first heading under the title in `CHANGELOG.md`, `framework/CHANGELOG.md` and `installer/CHANGELOG.md` with the same dated entry, using the format `## [Nex X.Y.Z] - YYYY-MM-DD`.
2. Set the root `VERSION` and the `VERSION` and `mix.exs` files in `framework/`, `nex_base/` and `installer/` to the new version. Document migration steps for breaking changes.
3. From the repository root, run `bash scripts/test-packages.sh` to test locally packaged starters. Run `bash scripts/publish_hex.sh --check` to verify archives, starter dependency versions and availability on Hex without uploading. This check expects a fresh version and dated changelogs.
4. Commit the verified release. From a clean `main`, an authorized maintainer runs `bash scripts/publish_hex.sh`. It repeats the checks and uploads `nex_core`, then `nex_base`, then `nex_new`.
5. If publication stops, check all three versions on Hex before retrying. Never overwrite a release. If any upload succeeded, prepare a new synchronized version.

## Working from source

Examples and the website use local path dependencies. The LiveView preview uses `bash scripts/install_dev.sh my_app --path ..`, which passes `--local` with the checkout path to an isolated generator. The generated app depends on the local framework and, for the SaaS starter, NexBase. Keep the checkout in place while building. The published 0.5.1 generator targets HTMX. The LiveView generator will default to Hex dependencies once matching packages are released.
