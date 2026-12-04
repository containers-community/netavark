#!/usr/bin/env bash
# Writes upstream's systemd units for the packages, as upstream's install.systemd does:
#   hack/generate-systemd.sh <output dir>
# Runs in the upstream checkout. *.service.in get @@NETAVARK@@ replaced with
# /usr/libexec/podman/netavark, where the packages install it.
set -euo pipefail

out="$1"
rm -rf "${out}"
mkdir -p "${out}"
for unit in contrib/systemd/system/*; do
  name="$(basename "${unit}")"
  case "${name}" in
  *.in) sed -e 's;@@NETAVARK@@;/usr/libexec/podman/netavark;g' "${unit}" >"${out}/${name%.in}" ;;
  *) cp "${unit}" "${out}/${name}" ;;
  esac
done
