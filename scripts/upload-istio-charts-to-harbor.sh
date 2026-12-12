#!/usr/bin/env bash
# ==============================================================================
# Download Istio Ambient & istio-csr Helm charts + container images and upload
# them to the local Harbor OCI registry (registry.ratlab.dev/library)
# ==============================================================================

set -euo pipefail

export PATH="/usr/local/bin:$PATH"

HELM_BIN="${HELM_BIN:-$(which helm 2>/dev/null || echo /usr/local/bin/helm)}"
DOCKER_BIN="${DOCKER_BIN:-$(which docker 2>/dev/null || echo /usr/bin/docker)}"

if ! command -v "${HELM_BIN}" >/dev/null 2>&1 && [ ! -x "${HELM_BIN}" ]; then
  echo "Error: Helm CLI is not installed or not executable at '${HELM_BIN}'." >&2
  exit 127
fi

ISTIO_VERSION="${1:-1.29.2}"
ISTIO_CSR_VERSION="${2:-v0.19.1}"
CERT_MANAGER_VERSION="${3:-v1.21.3}"
HARBOR_REGISTRY="${HARBOR_REGISTRY:-registry.ratlab.dev}"
HARBOR_PROJECT="${HARBOR_PROJECT:-library}"
HARBOR_USER="${HARBOR_USER:-admin}"
HARBOR_PASS="${HARBOR_PASS:-admin}"

TMP_DIR=$(mktemp -d /tmp/istio-helm-XXXXXX)
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "=== [1/4] Downloading Istio (${ISTIO_VERSION}) & istio-csr (${ISTIO_CSR_VERSION}) Helm charts ==="
cd "${TMP_DIR}"
for chart in base cni istiod ztunnel gateway; do
  "${HELM_BIN}" pull "oci://ghcr.io/istio/release/charts/${chart}" --version "${ISTIO_VERSION}"
done

"${HELM_BIN}" pull oci://quay.io/jetstack/charts/cert-manager-istio-csr --version "${ISTIO_CSR_VERSION}"
# Kargo chart subscription requires strict SemVer without leading 'v' (e.g. 0.19.1)
ISTIO_CSR_SEMVER="${ISTIO_CSR_VERSION#v}"
if [ "${ISTIO_CSR_SEMVER}" != "${ISTIO_CSR_VERSION}" ] && [ -f "cert-manager-istio-csr-${ISTIO_CSR_VERSION}.tgz" ]; then
  mkdir -p "${TMP_DIR}/csr-repack"
  tar -xzf "cert-manager-istio-csr-${ISTIO_CSR_VERSION}.tgz" -C "${TMP_DIR}/csr-repack"
  sed -i "s/^version: .*/version: ${ISTIO_CSR_SEMVER}/" "${TMP_DIR}/csr-repack/cert-manager-istio-csr/Chart.yaml"
  "${HELM_BIN}" package "${TMP_DIR}/csr-repack/cert-manager-istio-csr" -d "${TMP_DIR}"
  rm -rf "${TMP_DIR}/csr-repack"
fi

echo "=== [2/4] Authenticating with Harbor OCI registry (${HARBOR_REGISTRY}) ==="
echo "${HARBOR_PASS}" | "${HELM_BIN}" registry login "${HARBOR_REGISTRY}" \
  --username "${HARBOR_USER}" \
  --password-stdin \
  --insecure

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "${SCRIPT_DIR}/harbor-oci-guardrails.sh" ]; then
  # shellcheck source=scripts/harbor-oci-guardrails.sh
  source "${SCRIPT_DIR}/harbor-oci-guardrails.sh"
elif [ -f "/usr/local/bin/harbor-oci-guardrails.sh" ]; then
  # shellcheck source=/usr/local/bin/harbor-oci-guardrails.sh
  source "/usr/local/bin/harbor-oci-guardrails.sh"
else
  validate_harbor_image_ref() { [[ "$1" == *"/${HARBOR_PROJECT:-library}/docker-images/"* ]]; }
  validate_harbor_chart_repo() { [[ "$1" == *"/${HARBOR_PROJECT:-library}/helm-charts"* ]]; }
fi

echo "=== [3/4] Uploading Helm charts to Harbor OCI (oci://${HARBOR_REGISTRY}/${HARBOR_PROJECT}/helm-charts) ==="
CHART_TARGET="oci://${HARBOR_REGISTRY}/${HARBOR_PROJECT}/helm-charts"
validate_harbor_chart_repo "${CHART_TARGET}"
for pkg in *.tgz; do
  "${HELM_BIN}" push "${pkg}" "${CHART_TARGET}" --insecure-skip-tls-verify
  echo "[OK] Successfully pushed ${pkg} to ${CHART_TARGET}"
done

echo "=== [4/4] Mirroring Istio, istio-csr, and cert-manager container images to Harbor ==="
echo "${HARBOR_PASS}" | "${DOCKER_BIN}" login "${HARBOR_REGISTRY}" -u "${HARBOR_USER}" --password-stdin

harbor_tag_exists() {
  local repo="$1"
  local tag="$2"
  local url="https://${HARBOR_REGISTRY}/v2/${repo}/tags/list"
  curl -fsSk -u "${HARBOR_USER}:${HARBOR_PASS}" "${url}" 2>/dev/null | grep -qw "\"${tag}\""
}

mirror_image() {
  local src="$1"
  local dst="$2"
  validate_harbor_image_ref "${dst}"
  local repo_tag="${dst#${HARBOR_REGISTRY}/}"
  local repo="${repo_tag%:*}"
  local tag="${repo_tag##*:}"
  if harbor_tag_exists "${repo}" "${tag}"; then
    echo "[SKIP] ${dst} already exists in Harbor"
    return 0
  fi
  echo "Mirroring ${src} -> ${dst}"
  "${DOCKER_BIN}" pull "${src}"
  "${DOCKER_BIN}" tag "${src}" "${dst}"
  "${DOCKER_BIN}" push "${dst}"
}

mirror_image "docker.io/istio/pilot:${ISTIO_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/pilot:${ISTIO_VERSION}"
mirror_image "docker.io/istio/install-cni:${ISTIO_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/install-cni:${ISTIO_VERSION}"
mirror_image "docker.io/istio/ztunnel:${ISTIO_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/ztunnel:${ISTIO_VERSION}"
mirror_image "docker.io/istio/proxyv2:${ISTIO_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/proxyv2:${ISTIO_VERSION}"
mirror_image "quay.io/jetstack/cert-manager-istio-csr:${ISTIO_CSR_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/cert-manager-istio-csr:${ISTIO_CSR_VERSION}"
mirror_image "quay.io/jetstack/cert-manager-controller:${CERT_MANAGER_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/cert-manager-controller:${CERT_MANAGER_VERSION}"
mirror_image "quay.io/jetstack/cert-manager-cainjector:${CERT_MANAGER_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/cert-manager-cainjector:${CERT_MANAGER_VERSION}"
mirror_image "quay.io/jetstack/cert-manager-webhook:${CERT_MANAGER_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/cert-manager-webhook:${CERT_MANAGER_VERSION}"
mirror_image "quay.io/jetstack/cert-manager-startupapicheck:${CERT_MANAGER_VERSION}" "${HARBOR_REGISTRY}/${HARBOR_PROJECT}/docker-images/cert-manager-startupapicheck:${CERT_MANAGER_VERSION}"

echo "Successfully published Istio Ambient charts and images to ${HARBOR_REGISTRY}/${HARBOR_PROJECT}"
