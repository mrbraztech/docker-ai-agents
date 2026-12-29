---
name: AI Jail
description: Integrate a project with the agents-base image by adding project dependencies in a derived Dockerfile and matching Compose service without modifying the base image or weakening container isolation.
metadata:
  short-description: AI Jail - build project images from agents-base
---

# AI Jail

<!-- Managed by the AI Agents Workspace image; copied on container start. -->

Use this guidance when a project needs additional system packages, language
toolchains, or project-specific build steps in the agent container.

## Base image

The repository builds the shared base image:

```sh
./build.sh
# or
agents build
```

The result is `agents-base:latest`. Do not add project-specific dependencies
to the base image, its `Dockerfile`, or the team scripts. Create a project
Dockerfile that extends the base image.

## Derived Dockerfile

Keep the base entrypoint and the non-root runtime user. Install only what the
project needs, then switch back to the agent user:

```dockerfile
FROM agents-base:latest

USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        <project-packages> \
    && rm -rf /var/lib/apt/lists/*
USER agent

WORKDIR /workspace
```

Guidelines:

- Do not override `ENTRYPOINT` or `CMD`; the base entrypoint prepares mounted
  user directories and then runs the requested command.
- Do not run the final container as root.
- Do not copy credentials, tokens, SSH private keys, wallet data, or host
  secrets into the image.
- Pin versions where practical and prefer reproducible lockfiles.
- Keep `/opt/agents-team/` intact; team mode uses its scripts and role files.
- Add Docker only if the project already needs it; do not use a Docker socket.

## Compose service

Use a service name that `agents.sh` can select, normally `workspace`:

```yaml
services:
  workspace:
    build:
      context: .
      dockerfile: Dockerfile.agents
    image: project-agents:latest
    stdin_open: true
    tty: true
    working_dir: /workspace
```

`agents.sh` adds the per-workspace mount and working directory. Do not hardcode
`/workspace` as the only project path in scripts; use the current directory or
the environment provided by the launch.

Keep the security posture of the base setup: `no-new-privileges`, dropped
capabilities, no privileged mode, and no Docker socket unless the user
explicitly requires and reviews that change.

## Build and verify

The base image must exist before building the project image. `agents --build`
builds `agents-base`, not the project image. Build the project through Compose
or Docker explicitly:

```sh
docker compose -f compose.yaml build workspace
docker compose -f compose.yaml config
agents --dir . --service workspace codex --version
agents --dir . --service workspace bash
```

Run the project checks inside the container. Do not add production services,
ports, or network dependencies unless the project already requires them.

## Scope

Propose the project Dockerfile and Compose changes before editing when they
affect security, credentials, mounts, or runtime behavior. Keep the change
limited to the project integration; the shared base image remains owned by
this repository.
