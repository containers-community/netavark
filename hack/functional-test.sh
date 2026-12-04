#!/usr/bin/env bash
# Runs podman with the built netavark:
#   hack/functional-test.sh <dist dir>
# Starts a privileged container of upstream's quay.io/podman/stable image for Podman 6
# (needs docker and network access to quay.io), which brings podman, aardvark-dns and
# the rest of a podman setup that netavark 2 was released for. Replaces its netavark with
# the amd64 binary from <dist dir> and runs test/functional.bats as root and rootless, with
# the bats from mise.toml on PATH (mise install), mounted into the container.
# DOCKER_ARGS adds arguments to docker run (e.g. proxy settings).
set -euo pipefail

BASE=quay.io/podman/stable:v6
IMAGE=quay.io/libpod/alpine:latest

if [[ "$1" != --inside ]]; then
  dist="$(realpath "$1")"
  repo="$(cd "$(dirname "$0")/.." && pwd)"
  # bats-core's root: bin/bats and the libexec/ and lib/ it loads. bats is plain bash, so
  # the host's copy runs in the container too.
  bats="$(dirname "$(dirname "$(realpath "$(command -v bats)")")")"
  if [[ ! -d "${bats}/libexec/bats-core" ]]; then
    echo "no bats-core installation at ${bats} (mise shims? use mise exec or activate)" >&2
    exit 1
  fi
  # Anonymous volumes keep container storage off the overlay root filesystem.
  # shellcheck disable=SC2086 # DOCKER_ARGS is split on purpose
  docker run --rm --privileged --cgroupns=private ${DOCKER_ARGS:-} \
    -v "${dist}:/dist:ro" \
    -v "$(realpath "$0"):/functional-test.sh:ro" \
    -v "${repo}/test:/tests:ro" -v "${bats}:/bats:ro" \
    -v /var/lib/containers -v /home \
    "${BASE}" /functional-test.sh --inside
  exit
fi

install -m 755 /dist/netavark_x86_64-unknown-linux-musl/netavark /usr/libexec/podman/netavark

# su for the rootless run, pgrep for the tests; the image has neither.
dnf install -y -q --setopt=install_weak_deps=False util-linux procps-ng >/dev/null

# No systemd in this container: cgroupfs and file-based events and logs.
mkdir -p /etc/containers/containers.conf.d
cat >/etc/containers/containers.conf.d/50-test.conf <<'CONF'
[containers]
log_driver = "k8s-file"
[engine]
cgroup_manager = "cgroupfs"
events_logger = "file"
CONF

/usr/libexec/podman/netavark version
podman version
status=0

echo "=== root" >&2
IMAGE="${IMAGE}" /bats/bin/bats --formatter tap /tests/functional.bats || status=1

echo "=== rootless" >&2
su - podman -c "export IMAGE=${IMAGE} XDG_RUNTIME_DIR=/tmp/run-podman &&
  mkdir -p -m 700 \$XDG_RUNTIME_DIR && /bats/bin/bats --formatter tap /tests/functional.bats" || status=1

exit "${status}"
