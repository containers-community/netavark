#!/usr/bin/env bats
# Bridge networking with the built netavark: run as root and rootless by
# hack/functional-test.sh inside upstream's podman image. IMAGE is a small image with
# BusyBox (nc, nslookup).

load helpers

NETWORK=functional-test

setup_file() {
  podman pull -q "${IMAGE}" >/dev/null
  podman network rm -f "${NETWORK}" >/dev/null 2>&1 || true
}

teardown_file() {
  podman rm -f -t 0 server published >/dev/null 2>&1 || true
  podman network rm -f "${NETWORK}" >/dev/null 2>&1 || true
}

@test "podman uses our netavark" {
  run podman info --format '{{.Host.NetworkBackendInfo.Path}}'
  [ "${status}" -eq 0 ]
  expect_output /usr/libexec/podman/netavark
  run /usr/libexec/podman/netavark version
  [ "${status}" -eq 0 ]
  [[ "${output}" == *'"target": "x86_64-unknown-linux-musl"'* ]]
  [[ "${output}" == *'"default_fw_driver": "nftables"'* ]]
}

@test "network create" {
  run podman network create --subnet 10.89.42.0/24 "${NETWORK}"
  [ "${status}" -eq 0 ]
  run podman network inspect --format '{{range .Subnets}}{{.Subnet}}{{end}}' "${NETWORK}"
  [ "${status}" -eq 0 ]
  expect_output 10.89.42.0/24
}

@test "container gets an address on the network" {
  run podman run --rm --network "${NETWORK}" "${IMAGE}" ip -4 -o addr show eth0
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"inet 10.89.42."* ]]
}

@test "containers reach each other by name (aardvark-dns)" {
  podman run -d --name server --network "${NETWORK}" "${IMAGE}" \
    sh -c 'while true; do echo hello | nc -l -p 8080; done'
  run podman run --rm --network "${NETWORK}" "${IMAGE}" nslookup server
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"10.89.42."* ]]
  run podman run --rm --network "${NETWORK}" "${IMAGE}" sh -c 'nc -w 5 server 8080 </dev/null'
  [ "${status}" -eq 0 ]
  expect_output hello
}

@test "published port" {
  podman run -d --name published --network "${NETWORK}" -p 127.0.0.1:18080:8080 "${IMAGE}" \
    sh -c 'while true; do printf "HTTP/1.0 200 OK\r\n\r\npublished\n" | nc -l -p 8080; done' >/dev/null
  run curl -s --retry 5 --retry-connrefused --retry-delay 1 http://127.0.0.1:18080/
  [ "${status}" -eq 0 ]
  expect_output published
}

# On a network of its own: removing the containers above can fail inside the test
# container (rootless netns teardown), which teardown_file ignores.
@test "network rm" {
  podman network create "${NETWORK}-rm" >/dev/null
  run podman network rm "${NETWORK}-rm"
  [ "${status}" -eq 0 ]
  run podman network exists "${NETWORK}-rm"
  [ "${status}" -eq 1 ]
}
