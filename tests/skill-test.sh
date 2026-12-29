#!/usr/bin/env bash
#
# Verify that the shared AI Jail skill is installed into every
# harness skill catalog at container startup.

set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

home="${tmp}/home"
mkdir -p "$home/.codex/skills/project-dockerfile"
printf '%s\n' '<!-- Managed by the AI Agents Workspace image -->' \
    >"$home/.codex/skills/project-dockerfile/SKILL.md"

export HOME="$home"
export AGENTS_SKILLS_SOURCE="${repo_dir}/skills"
unset CODEX_HOME || true

"${repo_dir}/docker-entrypoint.sh" /bin/true

[ ! -e "$home/.codex/skills/project-dockerfile" ] || {
    printf 'skill test failed: legacy skill directory was not removed\n' >&2
    exit 1
}

codex_skill="${home}/.codex/skills/ai-jail/SKILL.md"
opencode_skill="${home}/.config/opencode/skills/ai-jail/SKILL.md"
pi_skill="${home}/.pi/agent/skills/ai-jail/SKILL.md"

[ -f "$codex_skill" ] || {
    printf 'skill test failed: Codex skill was not installed\n' >&2
    exit 1
}
[ -f "$opencode_skill" ] || {
    printf 'skill test failed: OpenCode skill was not installed\n' >&2
    exit 1
}
[ -f "$pi_skill" ] || {
    printf 'skill test failed: Pi skill was not installed\n' >&2
    exit 1
}
grep -Fq "name: AI Jail" "$codex_skill" ||
    {
        printf 'skill test failed: Codex skill has the wrong display name\n' >&2
        exit 1
    }
grep -Fq "FROM agents-base:latest" "$codex_skill" ||
    {
        printf 'skill test failed: Codex skill lacks the base image guidance\n' >&2
        exit 1
    }
grep -Fq "USER agent" "$opencode_skill" ||
    {
        printf 'skill test failed: OpenCode skill lacks the runtime user guidance\n' >&2
        exit 1
    }
grep -Fq "FROM agents-base:latest" "$pi_skill" ||
    {
        printf 'skill test failed: Pi skill lacks the base image guidance\n' >&2
        exit 1
    }

# A stale managed copy is refreshed from the image source.
printf 'stale\n' >>"$codex_skill"
"${repo_dir}/docker-entrypoint.sh" /bin/true
grep -Fq "FROM agents-base:latest" "$codex_skill" ||
    {
        printf 'skill test failed: stale skill was not refreshed\n' >&2
        exit 1
    }

grep -Fq "COPY skills/ /opt/agents-team/skills/" "${repo_dir}/Dockerfile" ||
    {
        printf 'skill test failed: Dockerfile does not copy the skills directory\n' >&2
        exit 1
    }
grep -Fq "skills/ai-jail/SKILL.md" "${repo_dir}/team/implementer.md" ||
    {
        printf 'skill test failed: implementer instructions do not reference the skill\n' >&2
        exit 1
    }
grep -Fq "skills/ai-jail/SKILL.md" "${repo_dir}/team/planner.md" ||
    {
        printf 'skill test failed: planner instructions do not reference the skill\n' >&2
        exit 1
    }

printf 'skill tests passed\n'
