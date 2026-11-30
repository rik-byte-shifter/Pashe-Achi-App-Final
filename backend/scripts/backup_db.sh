#!/usr/bin/env bash
set -euo pipefail

OUTPUT_FILE="${1:-pashe_achi_backup.dump}"
if [[ -z "${DATABASE_URL:-}" ]]; then
  echo "DATABASE_URL environment variable is required" >&2
  exit 1
fi

PG_URL="${DATABASE_URL/postgresql+asyncpg:\/\//postgresql:\/\/}"
echo "Creating custom-format PostgreSQL backup: ${OUTPUT_FILE}"
pg_dump --format=custom --no-owner --no-acl "${PG_URL}" -f "${OUTPUT_FILE}"

if [[ -n "${TEST_DATABASE_URL:-}" ]]; then
  TEST_PG_URL="${TEST_DATABASE_URL/postgresql+asyncpg:\/\//postgresql:\/\/}"
  echo "Verifying restore against TEST_DATABASE_URL..."
  pg_restore --no-owner --no-acl -d "${TEST_PG_URL}" "${OUTPUT_FILE}"
fi
