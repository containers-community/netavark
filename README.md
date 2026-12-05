[![CI](https://github.com/podman-container-tools-community/netavark/actions/workflows/ci.yaml/badge.svg)](https://github.com/podman-container-tools-community/netavark/actions/workflows/ci.yaml)
[![Release](https://github.com/podman-container-tools-community/netavark/actions/workflows/release.yaml/badge.svg)](https://github.com/podman-container-tools-community/netavark/actions/workflows/release.yaml)
[![GitHub license](https://img.shields.io/github/license/podman-container-tools-community/netavark)](https://github.com/podman-container-tools-community/netavark/blob/main/LICENSE)
[![Current Release](https://img.shields.io/github/release/podman-container-tools-community/netavark.svg?logo=github)](https://github.com/podman-container-tools-community/netavark/releases/latest)

# netavark (community build)

Community-maintained, static binaries and packages of
[netavark](https://github.com/containers/netavark), the container network stack of
podman and buildah. **These are not official releases.** They are built from unmodified
upstream source and are not supported by the upstream maintainers.

## Why this exists

Podman 6 and Buildah 1.44 need netavark 2.0 or newer. Debian 12 and 13, Ubuntu 24.04 and
26.04 and RHEL 9 ship netavark 1.x, so Podman 6 cannot be installed there, and upstream
publishes only a dynamically linked amd64 binary for a recent glibc. This project
provides:

- a static `netavark` binary (musl) for `linux/amd64` and `linux/arm64`,
- `.deb` and `.rpm` packages that replace the distribution's `netavark` package,
- every upstream release from 2.0 on.

netavark starts [aardvark-dns](https://github.com/podman-container-tools-community/aardvark-dns)
for container name resolution, built here the same way. netavark 2 creates firewall
rules with nftables only: the packages depend on the distribution's `nftables`.

## Install

### Packages

The packages are published through the
[distribution](https://github.com/podman-container-tools-community/distribution) repository.
They use epoch 5, above every distribution's netavark (Fedora 2, RHEL 9 3, RHEL 10 4,
Debian and Ubuntu none), so they replace it and later distribution updates don't switch
back. On Debian and Ubuntu, installing them removes the distribution's aardvark-dns 1.x,
which does not work with netavark 2; install our aardvark-dns with it.

### Binaries

`netavark-linux-<arch>` in each release is the bare binary; install it as
`/usr/libexec/podman/netavark`, where podman and buildah look for it. The
`netavark_<version>_linux_<arch>.tar.gz` archive also contains upstream's systemd units
(DHCP proxy, firewall reload) and `Cargo.lock`.

## Verify a binary

Download the binary (or archive, or package), `checksums.txt` and
`checksums.txt.sigstore.json` from the release. The examples use netavark `v2.1.0`.

1. **Signature of the checksums**, proving the file came from this repository's release
   workflow on `main`:

   ```sh
   cosign verify-blob \
     --certificate-identity https://github.com/podman-container-tools-community/netavark/.github/workflows/release.yaml@refs/heads/main \
     --certificate-oidc-issuer https://token.actions.githubusercontent.com \
     --bundle checksums.txt.sigstore.json \
     checksums.txt
   ```

2. **Checksum of the binary**:

   ```sh
   sha256sum --check --ignore-missing checksums.txt
   ```

3. **Build provenance** (optional, needs the GitHub CLI):

   ```sh
   gh attestation verify netavark-linux-amd64 --repo podman-container-tools-community/netavark
   ```

Releases up to v2.1.0 were built before this repository moved here from the
`containers-community` organization: verify those with `containers-community` in place of
`podman-container-tools-community` in the identity and in `--repo`. Their packages are
signed with the containers-community key (fingerprint
`B9D5 3525 D52C 03C8 56ED 38D3 54CB 7EDE 7DE7 72B1`), later ones with the key of the
[distribution](https://github.com/podman-container-tools-community/distribution)
repository.

`netavark version` shows the upstream commit and the build target
(`x86_64-unknown-linux-musl` or `aarch64-unknown-linux-musl`). Every release has an SBOM
per archive (`<archive>.sbom.json`), listing the crates from `Cargo.lock`.

## Trust model

- The source is upstream's Git tag; this repository holds build configuration only and
  never patches upstream.
- The crates are fetched from crates.io with `cargo --locked`: cargo builds exactly the
  versions in upstream's `Cargo.lock` and checks every download against its checksum
  there.
- The binaries are compiled in a job without secrets. The job that signs and publishes
  takes them from there and compiles nothing, so a crate's build script never runs
  next to the signing key.
- Builds are reproducible: the build time in the binary is the upstream commit's time,
  build paths are remapped and symbols stripped.
- Releases are built and signed only by `release.yaml` on `main`, keyless with cosign
  through GitHub OIDC, with a GitHub build provenance attestation for every file. The
  packages are also signed with the GPG key of the distribution repository.

## Which versions are released

Every upstream release from v2.0.0 on, within hours of its upstream release. Releases
before 2.0 are not built: distributions ship those already.

## Reproduce locally

You need [mise](https://mise.jdx.dev) (installs Rust, cargo-zigbuild, zig, protoc,
goreleaser and the other tools pinned in [`mise.toml`](mise.toml)):

```sh
git clone --branch v2.1.0 https://github.com/containers/netavark
cd netavark
git clone https://github.com/podman-container-tools-community/netavark .build
printf '/.build/\n/dist/\n/.zig-cache/\n/target/\n' >> .git/info/exclude
mise install -C .build
GITHUB_REPOSITORY=podman-container-tools-community/netavark GITHUB_REPOSITORY_OWNER=podman-container-tools-community \
  mise exec -C .build -- goreleaser release --config .build/.goreleaser.yaml --clean --skip=publish,sign
sha256sum dist/netavark_*-unknown-linux-musl/netavark
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).
