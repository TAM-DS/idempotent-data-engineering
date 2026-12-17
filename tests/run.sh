#!/usr/bin/env bash
# Real DuckDB CLI, local fixtures only. No user database or network access.
set -euo pipefail
cd "$(dirname "$0")/../2_Pipeline_ETL"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
db="$work/replay.duckdb"
duckdb --version
run_sql() {
    duckdb "$db" -bail -list -noheader "$@"
}
if ! run_sql -c '.read ../tests/replay.sql' >"$work/checks.log" 2>&1; then
    tail -40 "$work/checks.log"
    exit 1
fi
grep '^PASS ' "$work/checks.log"
test "$(grep -c '^PASS ' "$work/checks.log")" -eq 18 || { echo 'Missing SQL assertion output' >&2; exit 1; }

# Fail the last import with an orphan reference, then with a duplicate.
# The changed company and the prior edits in the snapshot expose a partial commit.
cp ../tests/fixtures/*.csv "$work/"
printf '3,Should Roll Back,https://invalid.example\n' >>"$work/company_dim.csv"
for bad_row in '101,999' '101,0'; do
    cp ../tests/fixtures/skills_job_dim.csv "$work/"
    printf '%s\n' "$bad_row" >>"$work/skills_job_dim.csv"
    if run_sql -c "SET VARIABLE source_dir = '$work';" -c '.read build_dw_marts.sql' >"$work/failure.log" 2>&1; then
        echo "Invalid bridge row accepted: $bad_row" >&2
        exit 1
    fi
    grep -qi 'constraint' "$work/failure.log" || { cat "$work/failure.log"; exit 1; }
    run_sql -c "SELECT CASE WHEN (SELECT count(*) FROM company_dim) = 2
                            AND (SELECT name FROM company_dim WHERE company_id = 1) = 'New name'
                            AND (SELECT count(*) FROM priority_mart.priority_jobs_snapshot) = 4
                      THEN 'PASS rollback for $bad_row' ELSE error('partial rebuild') END;"
done
