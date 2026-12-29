#!/usr/bin/env bash
#
# Verify that container startup marks the mounted workspace as a trusted Codex
# project, so the interactive CLI does not stop at the folder trust prompt.

set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
    printf 'codex trust test failed: %s\n' "$1" >&2
    exit 1
}

new_home() {
    local home="${tmp}/$1"

    mkdir -p "${home}/.codex"
    printf '%s' "${home}"
}

entry_count() {
    local config=$1 count=0

    if [ -f "$config" ]; then
        count=$(grep -Fc '[projects."/workspace"]' "$config" 2>/dev/null || true)
    fi
    printf '%s' "${count:-0}"
}

run_entrypoint() {
    "${repo_dir}/docker-entrypoint.sh" /bin/true
}

# A fresh configuration gains the workspace entry and keeps existing content.
home=$(new_home fresh)
config="${home}/.codex/config.toml"
printf '[tui]\nscreen_reader_detection_done = true\n' >"$config"
(
    export HOME="$home"
    export AGENTS_TEAM_WORKSPACE=/workspace
    unset CODEX_HOME AGENTS_CODEX_TRUST_WORKSPACE
    run_entrypoint
)
grep -Fq '[projects."/workspace"]' "$config" ||
    fail "the workspace was not marked as trusted"
grep -Fq 'trust_level = "trusted"' "$config" ||
    fail "the workspace trust level was not written"
grep -Fq '[tui]' "$config" ||
    fail "existing configuration was not preserved"

# Repeated container starts must not duplicate the entry.
(
    export HOME="$home"
    export AGENTS_TEAM_WORKSPACE=/workspace
    unset CODEX_HOME AGENTS_CODEX_TRUST_WORKSPACE
    run_entrypoint
)
[ "$(entry_count "$config")" = "1" ] ||
    fail "the workspace entry was duplicated"

# An explicit trust decision is never overridden.
home=$(new_home untrusted)
config="${home}/.codex/config.toml"
printf '[projects."/workspace"]\ntrust_level = "untrusted"\n' >"$config"
(
    export HOME="$home"
    export AGENTS_TEAM_WORKSPACE=/workspace
    unset CODEX_HOME AGENTS_CODEX_TRUST_WORKSPACE
    run_entrypoint
)
[ "$(entry_count "$config")" = "1" ] ||
    fail "an explicit project entry was duplicated"
grep -Fq 'trust_level = "untrusted"' "$config" ||
    fail "an explicit project entry was overridden"

# An inline projects table is left untouched instead of producing invalid TOML.
home=$(new_home inline)
config="${home}/.codex/config.toml"
printf 'projects = { "/workspace" = { trust_level = "trusted" } }\n' >"$config"
(
    export HOME="$home"
    export AGENTS_TEAM_WORKSPACE=/workspace
    unset CODEX_HOME AGENTS_CODEX_TRUST_WORKSPACE
    run_entrypoint 2>/dev/null
)
[ "$(entry_count "$config")" = "0" ] ||
    fail "an inline projects table was extended"
grep -Fq 'projects = { "/workspace"' "$config" ||
    fail "an inline projects table was modified"

# Opting out leaves the Codex prompt in place.
home=$(new_home optout)
config="${home}/.codex/config.toml"
(
    export HOME="$home"
    export AGENTS_TEAM_WORKSPACE=/workspace
    export AGENTS_CODEX_TRUST_WORKSPACE=0
    unset CODEX_HOME
    run_entrypoint
)
[ "$(entry_count "$config")" = "0" ] ||
    fail "the trust entry was written while disabled"

# Directories outside the container workspace mounts keep the prompt.
home=$(new_home outside)
config="${home}/.codex/config.toml"
(
    export HOME="$home"
    export AGENTS_TEAM_WORKSPACE=/tmp
    unset CODEX_HOME AGENTS_CODEX_TRUST_WORKSPACE
    run_entrypoint
)
[ "$(entry_count "$config")" = "0" ] ||
    fail "a directory outside the workspace mounts was trusted"

# Without the team variable the current container workspace is used.
if [ -d /workspace ]; then
    home=$(new_home cwd)
    config="${home}/.codex/config.toml"
    (
        cd /workspace
        export HOME="$home"
        unset CODEX_HOME AGENTS_TEAM_WORKSPACE AGENTS_CODEX_TRUST_WORKSPACE
        run_entrypoint
    )
    [ "$(entry_count "$config")" = "1" ] ||
        fail "the current workspace was not marked as trusted"
fi

printf 'codex trust tests passed\n'
