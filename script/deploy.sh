#!/usr/bin/env bash
set -euo pipefail

if [ -z "${PRIVATE_KEY:-}" ]; then
  echo "Error: PRIVATE_KEY environment variable is required." >&2
  exit 1
fi

if [ -z "${RPC_URL:-}" ]; then
  echo "Error: RPC_URL environment variable is required." >&2
  exit 1
fi

forge script script/DeployTheSchool.s.sol \
  --rpc-url "$RPC_URL" \
  --private-key "$PRIVATE_KEY" \
  --broadcast

# Notes:
# - This will broadcast transactions to the configured RPC endpoint.
# - Ensure `PRIVATE_KEY` and `RPC_URL` are set in your shell before running.

