# Development container for the homeserver GitOps repo.
#
# Pre-wired for the local model server (OpenAI-compatible API) at
# http://192.168.178.93:1234. Every LOCAL_LLM_* value can be overridden
# at runtime, e.g.:
#   podman run --rm -it -e LOCAL_LLM_MODEL_ID=some/other-model <image>
FROM docker.io/library/node:22-alpine

# Toolchain: opencode plus the GitOps/Kubernetes utilities this repo uses.
RUN apk add --no-cache \
      ca-certificates \
      curl \
      flux \
      git \
      gnupg \
      helm \
      jq \
      kubectl \
      kustomize \
      sops \
      yq \
    && npm install -g opencode-ai

# System-wide opencode config (highest precedence: /etc/opencode).
# Uses a custom "local" provider (OpenAI-compatible API) pointed at the
# local model server; baseURL/model id come from LOCAL_LLM_* env vars.
# The server requires no authentication.
RUN mkdir -p /etc/opencode && \
    printf '%s\n' \
      '{' \
      '  "$schema": "https://opencode.ai/config.json",' \
      '  "update": "disable",' \
      '  "model": "local/default",' \
      '  "provider": {' \
      '    "local": {' \
      '      "name": "Local LLM server",' \
      '      "npm": "@ai-sdk/openai-compatible",' \
      '      "options": {' \
      '        "baseURL": "{env:LOCAL_LLM_BASE_URL}"' \
      '      },' \
      '      "models": {' \
      '        "default": {' \
      '          "id": "{env:LOCAL_LLM_MODEL_ID}",' \
      '          "name": "Local default model",' \
      '          "attachment": false,' \
      '          "reasoning": true,' \
      '          "tool_call": true,' \
      '          "temperature": true,' \
      '          "limit": {' \
      '            "context": 131072,' \
      '            "output": 65536' \
      '          },' \
      '          "cost": {' \
      '            "input": 0,' \
      '            "output": 0' \
      '          }' \
      '        }' \
      '      }' \
      '    }' \
      '  }' \
      '}' \
      > /etc/opencode/opencode.json

# Defaults for the local model server; override with -e at runtime.
ENV LOCAL_LLM_BASE_URL="http://192.168.178.93:1234/v1" \
    LOCAL_LLM_MODEL_ID="benthecarman/Qwen4-35B-A3B-uncensored-MLX-4bit"

WORKDIR /workspace
ENTRYPOINT ["opencode"]
