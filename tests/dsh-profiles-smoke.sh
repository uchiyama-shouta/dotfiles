#!/usr/bin/env bash
set -euo pipefail

export HOME=$TMPDIR/home
web=$HOME/.dsh/profiles/web/cordis.patch.yml
acp=$HOME/.dsh/profiles/acp/cordis.patch.yml
activate=$TMPDIR/activate-dsh-profiles
check_rows() {
  local by_id='map(select(has("id")) | {key: .id, value: .}) | from_entries'
  yq -o=json '.' "$1" | jaq -e "($by_id) | $2"
}
sed "s|@TEST_HOME@|$HOME|g" "$1" > "$activate"
bash "$activate"

for patch in "$web" "$acp"; do
  test -w "$patch" && test ! -L "$patch"
  test "$(stat -c %a "$patch")" = 600
  check_rows "$patch" '
    .["agent-default-model"].config.model == "deepseek/deepseek-v4.1-flash-1214"
    and .["llm-pi-ai"].config.providers.openrouter.apiKeyEnv == "OPENROUTER_API_KEY"
    and .["llm-pi-ai"].config.providers["openrouter-custom"].apiKeyEnv == "OPENROUTER_CUSTOM_API_KEY"
    and .["llm-pi-ai"].config.providers["openrouter-custom"].models[0].id == "deepseek/deepseek-v4.1-flash-1214"
  '
done
check_rows "$web" '.["session-log-deepseek"].config.enabled == false and (has("acp") | not)'
check_rows "$acp" '.acp.inject == ["acpAppStartup", "credentials"] and (has("session-log-deepseek") | not)'

cat > "$acp" <<'YAML'
- id: acp
  inject: [existingService]
  config:
    model: local-model
    provider: local
- id: agent-default-model
  config:
    model: local-model
    provider: local
- id: llm-pi-ai
  config:
    providers:
      openrouter:
        apiKeyEnv: MY_EXISTING_OPENROUTER_KEY_REF
      local:
        baseURL: http://127.0.0.1:12345/v1
- insert:
    - id: local-plugin
      name: ./local-plugin.mjs
      disabled: !!js "false"
YAML
yq -i '(.[] | select(.id == "session-log-deepseek") | .config.enabled) = true' "$web"
bash "$activate"
yq -e '[.[] | select(.id == "acp")] | length == 1' "$acp"
check_rows "$acp" '
  .acp.inject == ["existingService", "acpAppStartup", "credentials"]
  and .acp.config.model == "local-model"
  and .["agent-default-model"].config.model == "local-model"
  and .["llm-pi-ai"].config.providers.openrouter == {apiKeyEnv: "MY_EXISTING_OPENROUTER_KEY_REF"}
  and .["llm-pi-ai"].config.providers.local.baseURL == "http://127.0.0.1:12345/v1"
  and .["llm-pi-ai"].config.providers["openrouter-custom"].apiKeyEnv == "OPENROUTER_CUSTOM_API_KEY"
'
yq -e '.[] | select(has("insert")) | .insert[0].disabled | tag == "!!js"' "$acp"
check_rows "$web" '.["session-log-deepseek"].config.enabled == false'
cp "$acp" "$TMPDIR/acp-first"
cp "$web" "$TMPDIR/web-first"
bash "$activate"
cmp "$acp" "$TMPDIR/acp-first"
cmp "$web" "$TMPDIR/web-first"

printf -- '[]\n---\n[]\n' > "$acp"
cp "$acp" "$TMPDIR/invalid"
if bash "$activate"; then
  echo 'Activation unexpectedly accepted multiple YAML documents' >&2
  exit 1
fi
cmp "$acp" "$TMPDIR/invalid"
