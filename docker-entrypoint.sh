#!/usr/bin/env bash

set -euo pipefail

ensure_dir() {
    local dir="$1"

    if [ -d "${dir}" ]; then
        if [ ! -w "${dir}" ]; then
            printf 'warning: %s is not writable by uid %s\n' "${dir}" "$(id -u)" >&2
        fi
        return 0
    fi

    if ! mkdir -p "${dir}" 2>/dev/null; then
        printf 'warning: could not create %s\n' "${dir}" >&2
    fi
}

ensure_dir "${HOME}/.config/opencode"
ensure_dir "${HOME}/.cache/opencode"
ensure_dir "${HOME}/.local/share/opencode"
ensure_dir "${HOME}/.local/state/opencode"
ensure_dir "${HOME}/.codex"
ensure_dir "${HOME}/.pi/agent"
ensure_dir "${HOME}/.ssh"

install_skills() {
    local source_root="${AGENTS_SKILLS_SOURCE:-/opt/agents-team/skills}"
    local source="${source_root}/ai-jail"
    local codex_home="${CODEX_HOME:-${HOME}/.codex}"
    local target legacy

    [ -f "${source}/SKILL.md" ] || return 0

    for legacy in \
        "${codex_home}/skills/project-dockerfile" \
        "${HOME}/.config/opencode/skills/project-dockerfile"
    do
        if [ -f "${legacy}/SKILL.md" ] &&
            grep -Fq "Managed by the AI Agents Workspace image" \
                "${legacy}/SKILL.md" 2>/dev/null; then
            rm -rf "${legacy}" 2>/dev/null || true
        fi
    done

    for target in \
        "${codex_home}/skills/ai-jail" \
        "${HOME}/.config/opencode/skills/ai-jail" \
        "${HOME}/.pi/agent/skills/ai-jail"
    do
        if ! mkdir -p "$(dirname "${target}")" 2>/dev/null; then
            printf 'warning: could not create skills directory for %s\n' \
                "${target}" >&2
            continue
        fi

        if [ -e "${target}/SKILL.md" ] &&
            ! grep -Fq "Managed by the AI Agents Workspace image" \
                "${target}/SKILL.md" 2>/dev/null; then
            printf 'warning: %s exists and is not managed; leaving it\n' \
                "${target}" >&2
            continue
        fi

        rm -rf "${target}" 2>/dev/null || true
        cp -R "${source}" "${target}" 2>/dev/null || {
            printf 'warning: could not install skill at %s\n' "${target}" >&2
        }
    done
}

install_skills

ensure_codex_trust() {
    local codex_home="${CODEX_HOME:-${HOME}/.codex}"
    local config="${codex_home}/config.toml"
    local workspace="${AGENTS_TEAM_WORKSPACE:-${PWD:-}}"

    [ "${AGENTS_CODEX_TRUST_WORKSPACE:-1}" = "0" ] && return 0
    [ -n "${workspace}" ] || return 0

    # Only the container workspace mounts are trusted automatically. Anything
    # else keeps the interactive Codex confirmation.
    case "${workspace}" in
        /workspace | /workspaces/?*) ;;
        *) return 0 ;;
    esac
    case "${workspace}" in
        *\'* | *\"* | *\\*) return 0 ;;
    esac

    mkdir -p "${codex_home}" 2>/dev/null || return 0

    if [ -f "${config}" ]; then
        # An inline `projects = {...}` table cannot be extended by appending a
        # table header, so leave that configuration alone.
        if grep -Eq '^[[:space:]]*projects[[:space:]]*=' "${config}"; then
            printf 'warning: %s defines projects inline; leaving Codex trust for %s unchanged\n' \
                "${config}" "${workspace}" >&2
            return 0
        fi

        if grep -F '[projects' "${config}" 2>/dev/null |
            grep -Fq "${workspace}"; then
            return 0
        fi
    fi

    {
        [ ! -s "${config}" ] || printf '\n'
        printf '[projects."%s"]\n' "${workspace}"
        printf 'trust_level = "trusted"\n'
    } >>"${config}" 2>/dev/null || {
        printf 'warning: could not record Codex trust for %s in %s\n' \
            "${workspace}" "${config}" >&2
        return 0
    }
}

ensure_codex_trust

# OpenCode (including the opencode-go provider) and Pi read the OpenCode
# Zen/Go API key from OPENCODE_API_KEY. Existing go.env files may still use
# OPENCODE_GO_API_KEY, so accept it as an alias.
if [ -n "${OPENCODE_GO_API_KEY:-}" ] && [ -z "${OPENCODE_API_KEY:-}" ]; then
    export OPENCODE_API_KEY="${OPENCODE_GO_API_KEY}"
fi

exec "$@"
