# Contributing

Thanks for helping out! This repository builds and publishes community builds of upstream
[netavark](https://github.com/containers/netavark): static binaries and packages. It holds
build and release configuration only. Changes to netavark itself belong
[upstream](https://github.com/containers/netavark).

These guidelines apply to everyone, whether a change is written by hand or with the help
of AI tools. Coding agents read the same rules through [`AGENTS.md`](AGENTS.md).

## Reporting a problem

- **Something wrong with our binaries, packages or releases**: open an
  [issue](https://github.com/podman-container-tools-community/netavark/issues/new) here. Tell us the
  version, how you installed it (archive, apt or rpm) and what you ran.
- **A bug in netavark itself**: check whether it also happens with an official build
  and, if it does, report it upstream.
- **A security issue**: don't open a public issue; use GitHub's private vulnerability
  reporting for this repository.

## What we accept

- Fixes and improvements to the build, packaging and workflows.
- New architectures or package formats.
- Tests and documentation.

We don't accept patches to upstream source code or builds from anything other than the
unmodified upstream release. Dependency updates are handled by Renovate.

## Making a change

1. For anything larger than a small fix, open an issue first.
2. Fork the repository and work on a branch.
3. Sign off every commit (`git commit -s`) to certify the
   [Developer Certificate of Origin](https://developercertificate.org/).
4. Open a pull request. Say what you changed, why, and how you tested it, and whether
   you used AI tools (see [AI guidance](#ai-guidance)).

Every pull request builds the newest release of each minor version, runs the tests
against it and lints the repository.

## Rules

- Work through pull requests; never push to `main`. Sign off every commit.
- Keep [netavark](https://github.com/podman-container-tools-community/netavark) and
  [aardvark-dns](https://github.com/podman-container-tools-community/aardvark-dns) equal: same
  filenames, workflow and step structure, script interfaces and wording, differing only
  where the tool needs it. A change to one is ported to the other. They follow the
  layout of skopeo, buildah and podman in this organization
  without their container images.
- Never use a cache in a release.
- Pin everything. Actions by commit SHA with a version comment, tools (including the
  Rust toolchain and cargo-zigbuild) in `mise.toml`/`mise.lock`. Renovate runs on Fridays
  (Europe/Berlin) with a 7-day minimum release age and automerges everything but major
  updates.
- Runners are `ubuntu-26.04`.
- apt and dnf get the packages through the
  [distribution](https://github.com/podman-container-tools-community/distribution) repository, which
  lists the `.deb` and `.rpm` assets of every release. Renaming or removing a package
  asset breaks its index there.
- The signing identity is `release.yaml@refs/heads/main` for `checksums.txt`;
  `release.yaml` must keep running on `main` only.
- Pull requests that only change Markdown build nothing (`ci.yaml` skips `test`).
- Keep `README.md` user-facing; everything for contributors belongs in this file.

## AI guidance

Using AI tools to help write your pull request is acceptable, but as the author you are
responsible for understanding every change. If you used AI tools to prepare your pull
request, disclose it in the description. Something like "This PR was written in part with
the assistance of generative AI" is enough.

Listing an AI tool as co-author, co-signing commits with an AI tool, or adding an
`Assisted-by`, `Co-developed-by` or similar trailer is not allowed. The `Signed-off-by`
line is yours: it certifies the DCO.

The commit message and the pull request description are how you tell maintainers and
other contributors why a change is made. Don't let AI write the commit message: it tends
to become a wall of text with code-level details that misses the original motivation. A
pull request with such a description is not reviewed until that is fixed.

Don't leave the first review of AI-generated changes to the reviewers. Review and test
them yourself before you open the pull request. Reviewers may ask about AI-assisted code,
and if you can't explain why a change was made, the pull request is closed.

Answer review comments yourself, without AI tools. Reviewers want to talk with you, not
with generated replies. If you don't engage with the reviewers directly, the pull request
is closed.

## Development

### Layout

The workflows check this repository out to `.build/` inside an upstream checkout.

```
.goreleaser.yaml                     build, archive, package and signing configuration
hack/upstream-releases.sh            upstream releases to build
hack/generate-systemd.sh             systemd units for the packages, from upstream's contrib/
hack/functional-test.sh              runs test/functional.bats with podman and the built netavark
hack/package-test.sh                 installs the built packages on Debian, Ubuntu, AlmaLinux and Fedora
hack/prebuilt/                       stand-ins for cargo and rustup in the jobs that package and sign
test/                                bats tests
.github/actions/setup/               hide .build/ from Git, install the mise tools
.github/workflows/test.yaml          build one release, run functional tests, package it, run package tests
.github/workflows/ci.yaml            pull requests: test.yaml for the newest release per minor
.github/workflows/lint.yaml          pull requests: super-linter
.github/workflows/sync.yaml          schedule and main: tag new releases, dispatch release.yaml on main
.github/workflows/release.yaml       dispatch on main with a version: test.yaml, release, publish
.github/linters/                     actionlint, zizmor and codespell configuration for super-linter
renovate.json                        action and mise tool updates
mise.toml, mise.lock                 Rust, cargo-zigbuild, zig, protoc, goreleaser, syft, cosign, bats
```

### How the build works

- The workflows check out upstream netavark at the release tag into the workspace root
  and this repository into `.build/`. The setup action hides `.build/` from Git, so
  goreleaser sees a clean upstream checkout, and installs the tools with mise.
- goreleaser's Rust builder runs `cargo zigbuild --release --locked --bin=netavark` for
  `x86_64-unknown-linux-musl` and `aarch64-unknown-linux-musl` on one amd64 runner; zig
  is the linker, so the binaries are static. `--locked` builds exactly the crates in
  upstream's `Cargo.lock`, checked against its checksums. netavark's `build.rs` compiles
  protobuf definitions, hence `protoc` in `mise.toml`.
- `SOURCE_DATE_EPOCH` is the commit time (netavark embeds a build time),
  `--remap-path-prefix` removes the runner's paths and `CARGO_PROFILE_RELEASE_STRIP`
  strips symbols, which keeps builds reproducible.
- The packages install the binary as `/usr/libexec/podman/netavark` and upstream's
  systemd units with `@@NETAVARK@@` filled in
  ([`hack/generate-systemd.sh`](hack/generate-systemd.sh)). Epoch 5 sorts above every
  distribution's netavark. They depend on `nftables` (netavark 2 calls `nft`), recommend
  aardvark-dns 2.0 or newer and provide `container-network-stack (= 2)` like Debian's
  package; the deb breaks aardvark-dns older than 2.0. The rpm recommendation is
  epoch-aware: RHEL 9 ships aardvark-dns 1.17 with epoch 3.
- The binaries are compiled once, in `test.yaml`'s `build` job, which has no secrets and a
  read-only token: cargo runs the build scripts and proc macros of every crate there.
  The `package` job of `test.yaml` and the `release` job of `release.yaml` take those
  binaries as an artifact and run goreleaser with [`hack/prebuilt/`](hack/prebuilt) first
  on `PATH`: its `cargo` hands goreleaser the prebuilt binary instead of compiling, its
  `rustup` does nothing. So no code from a crate runs in the job that holds the GPG key,
  the release token and the signing identity, and the released binaries are the tested
  ones. Never build in the `release` job.
- goreleaser signs `checksums.txt` with cosign (keyless), syft writes an SBOM per archive
  from the `Cargo.lock` inside it, and the packages are signed with the GPG key from the
  `GPG_PRIVATE_KEY` and `GPG_PASSPHRASE` secrets.

### Tests

[`test.yaml`](.github/workflows/test.yaml) builds one release without publishing, packages
the binaries in a second job the way `release.yaml` does, then:

- [`hack/functional-test.sh`](hack/functional-test.sh) runs
  [`test/functional.bats`](test/functional.bats) in a privileged container of upstream's
  `quay.io/podman/stable:v6` with its netavark replaced by ours, as root and rootless:
  network create, addresses, name resolution through aardvark-dns, a published port,
  network removal. It needs cgroup v2 (Podman 6).
- [`hack/package-test.sh`](hack/package-test.sh) installs the distribution's netavark
  and then our amd64 package on Debian 12/13, Ubuntu 24.04/26.04, AlmaLinux 9/10 and
  Fedora 43, and checks that ours replaced it and `nft` is there.

Tests run on amd64 only; arm64 is built and checked to be static.

Locally, with Docker and [mise](https://mise.jdx.dev), from the upstream checkout after
a build:

```sh
mise exec -C .build -- .build/hack/functional-test.sh dist
.build/hack/package-test.sh dist
```

`DOCKER_ARGS` adds arguments to `docker run` (e.g. proxy settings).

### CI and release workflows

- [`ci.yaml`](.github/workflows/ci.yaml) runs `test.yaml` on pull requests for the
  newest release of every minor version. Its `fail` job is the single required check: it
  is skipped when everything passed and fails when a job failed or was cancelled.
- [`sync.yaml`](.github/workflows/sync.yaml) runs every 6 hours, on every push to `main`
  and on demand. For every upstream release from `v2.0.0` on that has no published
  release here yet, it creates the tag on the repository's first commit and dispatches
  [`release.yaml`](.github/workflows/release.yaml) on `main`, at most
  `MAX_RELEASES_PER_RUN` per run (repository variable, default 10).
- `release.yaml` runs on `main` only, takes the upstream tag as `version`, runs
  `test.yaml`, creates the draft release from the binaries `test.yaml` built, with
  packages, signatures and attestations, and publishes it. Its `distribution` job starts
  `publish.yaml` in the distribution repository with a token of the organization's
  GitHub App (secrets `APP_AUTOMATION_CLIENT_ID` and `APP_AUTOMATION_PRIVATE_KEY`); it
  is skipped while those are not set, and the distribution's schedule picks the release
  up.
- `sync.yaml` does nothing until the repository variable `RELEASES_ENABLED` is `true`.
  Starting releases by hand:

  ```sh
  gh workflow run release.yaml --ref main -f version=v2.1.0
  ```
