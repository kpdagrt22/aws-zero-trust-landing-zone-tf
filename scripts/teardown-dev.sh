#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
BACKEND_FILE="${REPO_ROOT}/bootstrap.backend.hcl"
DEV_DIR="live/dev"

cd "${REPO_ROOT}"

if [[ ! -f "${BACKEND_FILE}" ]]; then
  echo "ERROR: ${BACKEND_FILE} not found. From the repository root, generate it with: terraform -chdir=bootstrap output -raw backend_hcl > bootstrap.backend.hcl" >&2
  exit 1
fi

if ! command -v terraform >/dev/null 2>&1; then
  echo "ERROR: terraform is not installed or not on PATH." >&2
  exit 1
fi

echo "==> Initializing ${DEV_DIR} with the existing remote backend configuration"
terraform -chdir="${DEV_DIR}" init -input=false -reconfigure -backend-config="../../bootstrap.backend.hcl"

echo "==> Destroying the ephemeral dev stack"
terraform -chdir="${DEV_DIR}" destroy -auto-approve

echo "==> Verifying no resources remain in ${DEV_DIR} state"
remaining="$(terraform -chdir="${DEV_DIR}" state list)"
if [[ -n "${remaining}" ]]; then
  echo "ERROR: Teardown incomplete; the following resources remain in state:" >&2
  printf '%s\n' "${remaining}" >&2
  exit 1
fi

echo "SUCCESS: live/dev state is empty and all tracked resources were destroyed."
