# LLM Gateway

`apps/llm-gateway/` runs a [LiteLLM](https://docs.litellm.ai/) proxy as the abstraction layer between the models and the consuming tools (paperless-ngx, hermes-agent). Apps point at one OpenAI-compatible endpoint — `http://gateway.llm-gateway.svc.cluster.local:4000/v1` in-cluster, or `https://llm.berlin.bruegner.com` through the ingress — and request a logical model group instead of a concrete provider model.

## Configuration

The gateway config (`litellm-config` ConfigMap) defines the groups. A group can back multiple deployments; the router fails over from a failing deployment to the next healthy one in the same group, with cooldowns benching a broken backend.

The `coding` group is backed by two deployments:

- the Mac-hosted model (LM Studio at `http://192.168.178.93:1234/v1`, listed first)
- Scaleway Generative APIs (`deepseek-v4-flash-0731`) as the cloud fallback

Local-first ordering makes the gateway prefer the Mac while it is healthy and fall back to Scaleway when it is down or slow. Switching between providers is then a config change, not a consumer change.

## Secrets and network

The deployment is stateless (no database); credentials live in the `credentials` secret (SOPS-encrypted: the Scaleway base URL, the Scaleway API key, and the gateway master key).

The NetworkPolicy allows egress to kube-dns, the Mac's LM Studio port on the LAN, and HTTPS to the public internet.

## Consumers

- **paperless-ngx** reads its endpoint and model from plain env values in the deployment (the `ai-credentials-gateway` secret only carries the API key)
- **hermes-agent** uses the `custom:gateway` provider with `OPENAI_BASE_URL`/`OPENAI_API_KEY` from `hermes-h-secrets`