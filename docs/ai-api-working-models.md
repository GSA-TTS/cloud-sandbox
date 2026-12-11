# AI API Configuration — Verified Working Models & Pi Harness Lifecycle

**Last Updated**: 2026-12-11 UTC
**Primary Harness**: `pi` (`@earendil-works/pi-coding-agent` v0.85.1)
**Lifecycle Registry**: `config/model-lifecycle-registry.json`
**Validation Reports**: `.cache/pi-validations/pi-broker-validation-*.json`

## Quick Start — Pi Harness & Broker Sync

### 1. Sync Live Broker Bindings into Pi (`~/.pi/agent`)

```bash
# Syncs AWS Bedrock, GCP Vertex, GCP Gemini, Azure OpenAI, and Azure Foundry
# bindings into ~/.pi/agent/{auth.json,models.json,settings.json} while
# reconciling against config/model-lifecycle-registry.json:
pnpm run pi:sync:brokers
```

### 2. Validate Brokered Models with Pi

```bash
# Non-destructively validates all brokered models in an isolated temp Pi dir:
pnpm run pi:validate:brokers

# Or validate a single provider slice:
bash scripts/validate-pi-broker-models.sh --provider aws
bash scripts/validate-pi-broker-models.sh --provider vertex
bash scripts/validate-pi-broker-models.sh --provider gemini
bash scripts/validate-pi-broker-models.sh --provider azure
bash scripts/validate-pi-broker-models.sh --provider foundry
```

### 3. Run Pi Against Any Brokered Model

```bash
# Key-backed providers (configured in ~/.pi/agent/auth.json):
pi --model sandbox-azure-openai/gpt-5-4-mini "Reply with OK only."
pi --model sandbox-gemini/gemini-3.5-flash "Reply with OK only."

# Identity-backed providers (use generated env files):
source ~/.pi/agent/broker-bedrock.env && pi --model amazon-bedrock/us.anthropic.claude-sonnet-4-6 "Reply with OK only."
source ~/.pi/agent/broker-google-vertex.env && pi --model google-vertex/gemini-2.5-flash "Reply with OK only."
```

---

## Model Lifecycle & Evolution Architecture

To prevent newly released or newly deprecated foundation models from breaking brokerpaks or requiring immediate Terraform rebuilds, model management is separated into three layers:

1. **Broker Provisioning & IAM Layer (`csb-brokerpak-{aws,azure,gcp}`)**:
   - **AWS Bedrock (`csb-aws-bedrock`)**: `terraform/bedrock/provision/data.tf` automatically strips regional inference-profile prefixes (`us.`, `global.`, `eu.`, `apac.`, `au.`, `jp.`, `us-gov.`) and grants IAM permissions to **both** the regional/cross-region inference profile ARN (`arn:aws:bedrock:*:*:inference-profile/*`) and the underlying foundation model ARN (`arn:aws:bedrock:*::foundation-model/*`), plus `bedrock:ListInferenceProfiles` and `bedrock:GetInferenceProfile`.
   - **GCP Vertex AI (`csb-google-vertex-ai`)**: Curates the active Gemini 2.5 / 3.x / 3.5–3.8 model IDs supported by Pi's `google-vertex` provider.
   - **Azure OpenAI & Foundry (`csb-azure-openai`, `csb-azure-foundry`)**: Uses `GlobalStandard` GPT-5.x deployments (`gpt-5-4`, `gpt-5-4-mini`, `gpt-5-5`, `gpt-5-3-codex`) and defaults `csb-azure-foundry` to chat-capable `gpt-5-4-mini`.

2. **Canonical Model Lifecycle Registry (`config/model-lifecycle-registry.json`)**:
   - Tracks model status (`active`, `preview`, `deprecated`, `retired`, `unsupported_surface`), `replacement_model_id`, `inference_profile_aliases` (mapping bare Bedrock IDs like `anthropic.claude-sonnet-4-6` to `us.anthropic.claude-sonnet-4-6`), `api_surface` (`openai-completions` vs `openai-responses`), and `pi_compat_overrides` (such as `maxTokens: 65535` for `google-vertex/gemini-2.5-flash-lite`).

3. **Pi Harness Reconciliation (`scripts/lib/model-catalog-common.sh`)**:
   - `reconcile_provider_models` runs during both `sync-pi-broker-config.sh` and `validate-pi-broker-models.sh`.
   - Automatically aliases bare Bedrock model IDs to their required inference profile IDs, migrates `deprecated` models to `replacement_model_id`, filters out `retired` models (e.g., `gemini-2.0-flash-001`, `openai.gpt-6-astra`), and excludes non-chat Gemini endpoints (TTS, Lyria audio, Interactions-only Deep Research/Omni, Computer-Use-only).

---

## Verified Working Models by Provider (Pi v0.85.1 — US & Global Endpoints Only)

### AWS Bedrock (`amazon-bedrock`) — 65 Verified Agentic Models (US & Global Only)

| Model Category | Pi Model IDs | Notes |
| --- | --- | --- |
| **Amazon Ergo & Nova** | `amazon-bedrock/us.amazon.ergo-1.0`, `global.amazon.ergo-1.0`, `us.amazon.nova-2-lite-v1:0`, `global.amazon.nova-2-lite-v1:0`, `amazon.nova-pro-v1:0`, `amazon.nova-lite-v1:0`, `amazon.nova-micro-v1:0` | Ergo 1.0 & Nova 2 Lite via `us.`/`global.` profiles; Nova 1.0 direct |
| **Anthropic Claude** | `amazon-bedrock/us.anthropic.claude-opus-5`, `us.anthropic.claude-sonnet-5`, `us.anthropic.claude-opus-4-8`, `us.anthropic.claude-opus-4-7`, `us.anthropic.claude-opus-4-6-v1`, `us.anthropic.claude-opus-4-5-20251101-v1:0`, `us.anthropic.claude-opus-4-1-20250805-v1:0`, `us.anthropic.claude-sonnet-4-6`, `us.anthropic.claude-sonnet-4-5-20250929-v1:0`, `us.anthropic.claude-haiku-4-5-20251001-v1:0`, `us.anthropic.claude-fable-5-2`, `global.anthropic.claude-fable-5-2`, `us.anthropic.claude-fable-5-1`, `us.anthropic.claude-fable-5` | Uses `us.` / `global.` cross-region inference profile; `claude-opus-4-1` compat override (`reasoning: false`) |
| **DeepSeek** | `amazon-bedrock/deepseek.v3.2`, `deepseek.v3-v1:0` | Direct on-demand passed (`r1` excluded because Bedrock Converse streaming does not support tool calls on `r1`) |
| **Google Gemma** | `amazon-bedrock/google.gemma-3-27b-it`, `google.gemma-3-4b-it` | Direct on-demand passed |
| **MiniMax** | `amazon-bedrock/minimax.minimax-m2.5`, `minimax.minimax-m2.1`, `minimax.minimax-m2` | Direct on-demand passed |
| **Mistral / Ministral / Voxtral** | `amazon-bedrock/mistral.mistral-large-3-675b-instruct`, `mistral.devstral-2-123b`, `mistral.magistral-small-2509`, `mistral.pixtral-large-2502-v1:0`, `mistral.ministral-3-14b-instruct`, `mistral.ministral-3-8b-instruct`, `mistral.ministral-3-3b-instruct`, `mistral.voxtral-small-24b-2507`, `mistral.voxtral-mini-3b-2507` | All 9 passed |
| **Moonshot Kimi** | `amazon-bedrock/us.moonshotai.kimi-k3.1`, `global.moonshotai.kimi-k3.1`, `moonshotai.kimi-k2.5`, `moonshot.kimi-k2-thinking` | Kimi K3.1 via `us.`/`global.` profiles; K2.5/K2 direct |
| **NVIDIA Nemotron** | `amazon-bedrock/nvidia.nemotron-super-3-120b`, `nvidia.nemotron-nano-3-30b`, `nvidia.nemotron-nano-12b-v2`, `nvidia.nemotron-nano-9b-v2` | All 4 passed |
| **OpenAI (Bedrock)** | `amazon-bedrock/us.openai.gpt-6.2-sol`, `global.openai.gpt-6.2-sol`, `us.openai.gpt-6.2-astra`, `global.openai.gpt-6.2-astra`, `us.openai.gpt-6.1-terra`, `global.openai.gpt-6.1-terra`, `global.openai.gpt-5.6-luna`, `global.openai.gpt-5.6-sol`, `global.openai.gpt-5.6-terra`, `openai.gpt-5.5`, `openai.gpt-5.4`, `openai.gpt-oss-120b-1:0`, `openai.gpt-oss-20b-1:0`, `openai.gpt-oss-safeguard-120b`, `openai.gpt-oss-safeguard-20b` | `gpt-6.*` & `gpt-5.6-*` via `us.`/`global.` profiles; `gpt-oss-*` direct |
| **Qwen 3** | `amazon-bedrock/qwen.qwen3-coder-next`, `qwen.qwen3-coder-480b-a35b-v1:0`, `qwen.qwen3-coder-30b-a3b-v1:0`, `qwen.qwen3-next-80b-a3b`, `qwen.qwen3-235b-a22b-2507-v1:0`, `qwen.qwen3-vl-235b-a22b`, `qwen.qwen3-32b-v1:0` | Direct on-demand passed |
| **xAI Grok & Z.ai GLM** | `amazon-bedrock/us.xai.grok-4.7`, `us.zai.glm-5.4`, `global.zai.glm-5.4`, `us.zai.glm-5.3`, `zai.glm-5`, `zai.glm-4.7`, `zai.glm-4.7-flash` | Passed via `us.`/`global.` profiles and direct on-demand |

### GCP Gemini API (`sandbox-gemini`) — 30 Confirmed Working Models (30/30 Passed) 🌟

| Model | Pi Model ID | Status |
| --- | --- | --- |
| `gemini-4-argon`, `gemini-4-carbon`, `gemini-4-hydrogen`, `gemini-4-neon` | `sandbox-gemini/gemini-4-*` | ✅ Passed |
| `gemini-3.8-flash`, `gemini-3.7-flash`, `gemini-3.6-flash`, `gemini-3.5-flash`, `gemini-3.5-flash-lite` | `sandbox-gemini/gemini-3.*` | ✅ Passed |
| `gemini-3.1-pro-preview`, `gemini-3.1-pro-preview-customtools`, `gemini-3.1-flash-lite`, `gemini-3.1-flash-lite-preview`, `gemini-3-flash-preview` | `sandbox-gemini/gemini-3*` | ✅ Passed |
| `gemini-3.1-flash-image`, `gemini-3.1-flash-image-preview`, `gemini-3.1-flash-lite-image`, `gemini-3-pro-image`, `gemini-3-pro-image-preview` | `sandbox-gemini/gemini-*-image*` | ✅ Passed |
| `gemini-2.5-pro`, `gemini-2.5-flash`, `gemini-2.5-flash-lite` | `sandbox-gemini/gemini-2.5-*` | ✅ Passed |
| `gemini-flash-latest`, `gemini-flash-lite-latest`, `gemini-pro-latest` | `sandbox-gemini/gemini-*-latest` | ✅ Passed |
| `gemma-4-31b-it`, `gemma-4-26b-a4b-it`, `gemini-robotics-er-2-preview`, `gemini-nano-banana-2.1`, `nano-banana-pro-preview` | `sandbox-gemini/<model>` | ✅ Passed |

### GCP Vertex AI (`google-vertex`) — 12 Verified Global Vertex Models (7/7 Broker Grant Passed)

| Model | Pi Model ID | Status |
| --- | --- | --- |
| `gemini-4-argon` | `google-vertex/gemini-4-argon` | ✅ Passed (`GOOGLE_CLOUD_LOCATION=global`, `reasoning: false` override) |
| `gemini-3.8-flash`, `gemini-3.7-flash`, `gemini-3.5-flash`, `gemini-3.5-flash-lite` | `google-vertex/gemini-3.*` | ✅ Passed (`GOOGLE_CLOUD_LOCATION=global`) |
| `gemini-3.1-pro-preview`, `gemini-3.1-pro-preview-customtools`, `gemini-3.1-flash-lite`, `gemini-3-flash-preview` | `google-vertex/gemini-3*` | ✅ Passed (`GOOGLE_CLOUD_LOCATION=global`) |
| `gemini-2.5-pro`, `gemini-2.5-flash`, `gemini-2.5-flash-lite` | `google-vertex/gemini-2.5-*` | ✅ Passed (`maxTokens: 65535` override on `gemini-2.5-flash-lite`) |

### Azure OpenAI (`sandbox-azure-openai`) — 4/4 Passed (Scaled to 100k TPM)

| Model | Pi Model ID | Status |
| --- | --- | --- |
| `gpt-5.3-codex` | `sandbox-azure-openai/gpt-5-3-codex` | ✅ Passed (`api: "openai-responses"`, scaled 10k → 100k TPM) |
| `gpt-5.4` | `sandbox-azure-openai/gpt-5-4` | ✅ Passed (`api: "openai-completions"`, scaled 10k → 100k TPM) |
| `gpt-5.4-mini` | `sandbox-azure-openai/gpt-5-4-mini` | ✅ Passed (`api: "openai-completions"`, scaled 10k → 100k TPM) |
| `gpt-5.5` | `sandbox-azure-openai/gpt-5-5` | ✅ Passed (`api: "openai-completions"`, scaled 10k → 100k TPM) |

---

## Zed Configuration

### Step 1: Extract credentials

```bash
source <(bash scripts/extract-ai-configs.sh)
```

### Step 2: Update Zed settings

Edit `~/.config/zed/settings.json`:

```json
{
  "assistant": {
    "default_model": {
      "provider": "openai",
      "model": "gpt-4o"
    }
  }
}
```

### Step 3: Export env vars in shell profile

Add to `~/.zshrc` or `~/.bashrc`:

```bash
# For Azure OpenAI (recommended)
export OPENAI_API_KEY='[your-azure-api-key]'
export OPENAI_API_BASE='[your-azure-endpoint]/openai/v1'
export OPENAI_MODEL_NAME='gpt-5-4-mini'

# Or for Gemini API
export GEMINI_API_KEY='[your-gemini-api-key]'
```

### Step 4: Use Zed Assistant

In Zed:
- Press `Cmd+Shift+A` to open the assistant
- Type your question
- Zed reads env vars to route requests to your configured provider

**If assistant doesn't appear**:
1. Check Zed version: `zed --version` (needs 0.1.305+)
2. Ensure env vars are exported: `echo $OPENAI_API_KEY`
3. Restart Zed

---

## OpenCode Configuration

### Step 1: Launch broker session

```bash
bash scripts/launch-opencode-broker-session.sh
```

This sets up configs for all five brokers: AWS Bedrock, GCP Vertex, GCP Gemini, Azure OpenAI, Azure Foundry.

### Step 2: Test a model

```bash
opencode run --model sandbox-azure-openai/gpt-5-4-mini "hello"
```

Expected output:
```
Response: hi
```

### Step 3: List available models per provider

```bash
opencode models amazon-bedrock      # 2 models
opencode models google-vertex       # 2 models
opencode models sandbox-gemini      # 19 models (best choice!)
opencode models sandbox-azure-openai # 4 models
opencode models sandbox-foundry     # 1 model (embedding-only)
```

### Step 4: Interactive chat

```bash
opencode run --model sandbox-gemini/gemini-2.5-flash
# Type questions interactively, Ctrl+D to exit
```

---

## Troubleshooting

### "Model not found in OpenCode catalog"

Some broker models aren't registered with OpenCode's provider SDKs yet.

**Solution**: Check validation report for "unsupported" status:

```bash
jq '.results[] | select(.run_status=="unsupported") | .broker_model_id' \
  .cache/opencode-validations/*.json | sort | uniq
```

### "Permission denied" in Bedrock

IAM policy too restrictive. Verify broker policy includes:

```json
{
  "Action": [
    "bedrock:InvokeModel",
    "bedrock:InvokeModelWithResponseStream"
  ],
  "Resource": "*",
  "Effect": "Allow"
}
```

Script to update: `bash scripts/iam-bootstrap-aws.sh <user> <profile>`

### "Project does not have access" in Vertex

Service account missing Vertex AI permissions.

**Solution**: Grant service account role:

```bash
gcloud projects add-iam-policy-binding PROJECT_ID \
  --member=serviceAccount:SA_EMAIL \
  --role=roles/vertexai.modelAgentUser
```

Or update broker service definition to use different model grant list.

### CF token expired

Re-authenticate:

```bash
cf login -a api.fr.cloud.gov --sso
# Select org: gsa-tts-iae-lava-beds
# Select space: dev
```

---

## Environment Variables Reference

### AWS Bedrock

```bash
export AWS_ACCESS_KEY_ID='...'
export AWS_SECRET_ACCESS_KEY='...'
export AWS_REGION='us-east-1'
```

### GCP Vertex AI

```bash
export GOOGLE_APPLICATION_CREDENTIALS='~/.config/gcloud/vertex-sandbox.json'
export GOOGLE_CLOUD_PROJECT='project-id'
export VERTEX_LOCATION='us-central1'
```

### GCP Gemini API

```bash
export GEMINI_API_KEY='...'
```

### Azure OpenAI

```bash
export AZURE_OPENAI_API_KEY='...'
export AZURE_OPENAI_ENDPOINT='https://...openai.azure.com/'
export AZURE_OPENAI_API_VERSION='2024-08-01-preview'
```

### Azure Foundry

```bash
export FOUNDRY_OPENAI_API_KEY='...'
export FOUNDRY_OPENAI_API_BASE='https://...openai.azure.com/'
export FOUNDRY_OPENAI_API_VERSION='2024-02-01'
export FOUNDRY_MODEL_NAME='gpt-5-4-mini'
export FOUNDRY_DEPLOYMENT_NAME='gpt-5-4-mini'
```

---

## Next Steps

1. **Zed + Azure OpenAI**: Quickest path with 4 confirmed models
2. **OpenCode + Gemini**: Most models available (19 working)
3. **Bedrock or Vertex**: Requires IAM/RBAC fixes before reliable use
4. **Foundry**: Currently embedding-only; plan to enable chat models later

See `docs/ai-api-config-extraction.md` for detailed step-by-step instructions.
