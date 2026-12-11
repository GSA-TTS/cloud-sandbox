#!/usr/bin/env bash

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: Required command not found: $cmd" >&2
    exit 1
  fi
}

timestamp_utc() {
  date -u +%Y-%m-%dT%H:%M:%SZ
}

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-'
}

load_env_file() {
  local env_file="$1"

  if [[ -f "$env_file" ]]; then
    # shellcheck source=/dev/null
    set -a; source "$env_file"; set +a
  fi
}

normalize_gcp_credentials_to_file() {
  local output_file="$1"

  if [[ -z "${GOOGLE_CREDENTIALS:-}" ]]; then
    echo "ERROR: GOOGLE_CREDENTIALS is not set; cannot create a temporary gcloud key file." >&2
    exit 1
  fi

  node - "${GOOGLE_CREDENTIALS}" "$output_file" <<'NODE'
const fs = require('fs');

const raw = process.argv[2];
const outputFile = process.argv[3];
const fixed = raw.replace(/"private_key": "([\s\S]*?)", "client_email"/, (_, key) => {
  return `"private_key": ${JSON.stringify(key)}, "client_email"`;
});

JSON.parse(fixed);
fs.writeFileSync(outputFile, fixed);
NODE
}

ensure_gcloud_adc_guidance() {
  local project_id="$1"

  cat >&2 <<EOF
ERROR: Could not authenticate gcloud for Model Garden catalog refresh.
Use one of these paths:
  1. Populate scripts/envs/gcp.env with GOOGLE_CREDENTIALS and GOOGLE_PROJECT.
  2. Or run:
     gcloud auth login --update-adc
     gcloud config set project "$project_id"
     gcloud auth application-default set-quota-project "$project_id"
EOF
  exit 1
}

model_lifecycle_registry_path() {
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  printf '%s' "${MODEL_LIFECYCLE_REGISTRY:-$(cd "${script_dir}/../.." && pwd)/config/model-lifecycle-registry.json}"
}

reconcile_provider_models() {
  local provider_id="$1"
  local input_json="$2"
  local registry_file
  registry_file="$(model_lifecycle_registry_path)"

  if [[ ! -f "$registry_file" ]]; then
    printf '%s' "$input_json"
    return 0
  fi

  jq -n \
    --arg provider "$provider_id" \
    --argjson raw_models "$input_json" \
    --slurpfile reg "$registry_file" '
    ($reg[0] // {}) as $registry
    | ($registry.policy // {}) as $policy
    | ($registry.providers[$provider] // {}) as $prov
    | ($prov.inference_profile_aliases // {}) as $aliases
    | ($prov.models // {}) as $meta
    | ($prov.pi_compat_overrides // {}) as $overrides
    | ($prov.custom_models // []) as $custom_models
    | ($policy.exclude_statuses_from_defaults // ["retired", "unsupported_surface"]) as $excluded_statuses
    | ($policy.gemini_exclude_patterns // []) as $gemini_excludes
    | ([
        ($raw_models + $custom_models)[]? as $item
        | (if ($item | type) == "string" then { id: $item, name: $item } else $item end) as $obj
        | ($obj.id // "") as $orig_id
        | ($aliases[$orig_id] // $orig_id) as $aliased_id
        | ($meta[$orig_id] // $meta[$aliased_id] // {}) as $entry
        | ($entry.status // "active") as $status
        | (
            if ($status == "deprecated") and (($policy.auto_alias_deprecated // true) == true) and (($entry.replacement_model_id // "") != "")
            then $entry.replacement_model_id
            else $aliased_id
            end
          ) as $effective_id
        | ($meta[$effective_id] // $entry) as $effective_entry
        | ($effective_entry.status // $status) as $effective_status
        | select(($excluded_statuses | index($effective_status)) == null)
        | select(
            if $provider == "amazon-bedrock"
            then ($effective_id | test("^(eu|apac|au|jp|ca|in|us-gov)\\.") | not)
            else true
            end
          )
        | select(
            if $provider == "sandbox-gemini" and ($gemini_excludes | length) > 0
            then ([ $gemini_excludes[] as $pat | ($effective_id | test($pat; "i")) ] | any | not)
            else true
            end
          )
        | ($obj + {
            id: $effective_id,
            name: (if ($obj.name // "") == "" or ($obj.name == $orig_id) then $effective_id else $obj.name end)
          } + ($overrides[$effective_id] // {}))
      ]
    | unique_by(.id))
  '
}