#!/usr/bin/env bash
# ==============================================================================
# Guardrails for Harbor OCI layout:
#   - Container images MUST live under: <registry>/<project>/docker-images/<name>
#   - Helm charts MUST live under:     oci://<registry>/<project>/helm-charts
# ==============================================================================

validate_harbor_image_ref() {
  local ref="$1"
  local project="${HARBOR_PROJECT:-library}"
  if [[ "${ref}" != *"/${project}/docker-images/"* ]]; then
    echo "[GUARDRAIL ERROR] Container image '${ref}' MUST be pushed under '${project}/docker-images/<image-name>'!" >&2
    return 1
  fi
}

validate_harbor_chart_repo() {
  local repo="$1"
  local project="${HARBOR_PROJECT:-library}"
  if [[ "${repo}" != *"/${project}/helm-charts" && "${repo}" != *"/${project}/helm-charts/"* ]]; then
    echo "[GUARDRAIL ERROR] Helm chart target '${repo}' MUST be pushed under '${project}/helm-charts'!" >&2
    return 1
  fi
}
