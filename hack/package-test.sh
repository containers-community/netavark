#!/usr/bin/env bash
# Installs the built amd64 deb and rpm packages on the distributions they are for:
#   hack/package-test.sh <dist dir>
# Each distribution runs in a docker container (needs network access to its mirrors),
# installs the package with the distribution's own netavark replaced, and checks that
# /usr/libexec/podman/netavark is ours and runs. DOCKER_ARGS adds arguments to docker run
# (e.g. proxy settings); APT_ARGS adds options to apt-get.
set -euo pipefail

DEB_IMAGES=(docker.io/library/debian:12 docker.io/library/debian:13 docker.io/library/ubuntu:24.04 docker.io/library/ubuntu:26.04)
RPM_IMAGES=(quay.io/almalinuxorg/almalinux:9 quay.io/almalinuxorg/almalinux:10 quay.io/fedora/fedora:43)

dist="$(realpath "$1")"
version="$(jq -r .version "${dist}/metadata.json")"
status=0

# Runs in each container, after the install; VERSION comes from docker run -e.
# shellcheck disable=SC2016 # expanded in the container
check='out="$(/usr/libexec/podman/netavark version)"
echo "${out}"
grep -q "\"version\": \"${VERSION}\"" <<<"${out}"
grep -q "\"target\": \"x86_64-unknown-linux-musl\"" <<<"${out}"
command -v nft'

for image in "${DEB_IMAGES[@]}"; do
  echo "=== ${image}" >&2
  # shellcheck disable=SC2086 # DOCKER_ARGS and APT_ARGS are split on purpose
  docker run --rm ${DOCKER_ARGS:-} -e VERSION="${version}" -v "${dist}:/dist:ro" "${image}" bash -c "set -e
    export DEBIAN_FRONTEND=noninteractive
    apt-get ${APT_ARGS:-} update -qq
    apt-get ${APT_ARGS:-} install -y -qq netavark >/dev/null
    apt-get ${APT_ARGS:-} install -y -qq /dist/netavark_${version}_amd64.deb >/dev/null
    dpkg-query -W -f '\${Version}\n' netavark
    ${check}" || status=1
done

for image in "${RPM_IMAGES[@]}"; do
  echo "=== ${image}" >&2
  # shellcheck disable=SC2086 # DOCKER_ARGS is split on purpose
  docker run --rm ${DOCKER_ARGS:-} -e VERSION="${version}" -v "${dist}:/dist:ro" "${image}" bash -c "set -e
    dnf install -y -q netavark >/dev/null
    dnf install -y -q /dist/netavark-${version}-1.x86_64.rpm >/dev/null
    rpm -q netavark
    ${check}" || status=1
done

exit "${status}"
