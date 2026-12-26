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

# Plugin installation is explicit; activation alone must not initialize pstack.
test ! -e "$HOME/.dsh/pstack-models.json"
test ! -e "$HOME/.dsh/pstack-settings.json"
for profile in web acp; do
  printf '{"private":true,"dependencies":{"dsh-pstack":"0.5.2","other-plugin":"1.2.3"}}\n' > "$HOME/.dsh/profiles/$profile/package.json"
done
bash "$activate"
models=$HOME/.dsh/pstack-models.json
settings=$HOME/.dsh/pstack-settings.json
jaq -e '
  .version == 2
  and (.roles | length) == 9
  and .roles["feature, refactoring"][0].provider == "openrouter-custom"
  and .roles["feature, refactoring"][0].model == "deepseek/deepseek-v4.1-flash-1214"
  and .roles["judgment and prose"][0] == {kind:"route",provider:"chatgpt",model:"gpt-6.1-sol",effort:"high"}
  and .roles["interrogate reviewers"][0].provider == "chatgpt"
' "$models"
jaq -e '.version == 1 and .potetoDefault == false' "$settings"
check_rows "$acp" '
  .acp.inject == ["existingService", "acpAppStartup", "credentials", "agentPresets", "pstackPotetoMode"]
  and .acp.config.model == "local-model"
  and .["agent-team"].config.defaultEnabled == false
'
yq -e '[.[] | select(has("insert")) | .insert[] | select(.id == "agent-preset-registry")] | length == 1' "$acp"
yq -e '[.[] | select(has("insert")) | .insert[] | select(.id == "preset-standard")] | length == 1' "$acp"
yq -e '[.[] | select(has("insert")) | .insert[] | select(.id == "agent-preset-registry")] | length == 0' "$web"
yq -e '.[] | select(has("insert")) | .insert[] | select(.id == "local-plugin") | .disabled | tag == "!!js"' "$acp"

printf 'private-credential-sentinel\n' > "$HOME/.dsh/.credentials.yaml"
cp "$HOME/.dsh/.credentials.yaml" "$TMPDIR/credential-before"
cp "$HOME/.dsh/profiles/acp/package.json" "$TMPDIR/manifest-before"
jaq '.budget = "small" | .roles["bug-fix"] = [{kind:"inherit",alias:"inherit-parent"}] | del(.roles["swarm workers"])' "$models" > "$TMPDIR/custom-models"
cp "$TMPDIR/custom-models" "$models"
printf '{"version":1,"potetoDefault":true,"extra":"keep"}\n' > "$settings"
yq -i '(.[] | select(.id == "agent-team") | .config) = {"defaultEnabled": true, "maxTasks": 42}' "$acp"
yq -i '(.[] | select(has("insert")) | .insert[] | select(.id == "agent-preset-registry") | .config.default) = "custom"' "$acp"
bash "$activate"
jaq -e '.budget == "small" and .roles["bug-fix"] == [{kind:"inherit",alias:"inherit-parent"}] and .roles["swarm workers"][0].provider == "openrouter-custom"' "$models"
jaq -e '.potetoDefault == false and .extra == "keep"' "$settings"
check_rows "$acp" '.["agent-team"].config == {defaultEnabled:false,maxTasks:42}'
yq -e '.[] | select(has("insert")) | .insert[] | select(.id == "agent-preset-registry") | .config.default == "custom"' "$acp"
for target in "$acp" "$web" "$models" "$settings"; do
  cp "$target" "$TMPDIR/$(basename "$(dirname "$target")")-$(basename "$target")"
  test "$(stat -c %a "$target")" = 600
done
bash "$activate"
for target in "$acp" "$web" "$models" "$settings"; do
  cmp "$target" "$TMPDIR/$(basename "$(dirname "$target")")-$(basename "$target")"
done
cmp "$HOME/.dsh/.credentials.yaml" "$TMPDIR/credential-before"
cmp "$HOME/.dsh/profiles/acp/package.json" "$TMPDIR/manifest-before"

cp "$models" "$TMPDIR/valid-models"
printf '{"version":99,"roles":{}}\n' > "$models"
cp "$models" "$TMPDIR/invalid-models"
if bash "$activate"; then
  echo 'Activation unexpectedly accepted an unsupported pstack schema' >&2
  exit 1
fi
cmp "$models" "$TMPDIR/invalid-models"
cp "$TMPDIR/valid-models" "$models"
mv "$models" "$TMPDIR/symlink-models"
ln -s "$TMPDIR/symlink-models" "$models"
if bash "$activate"; then
  echo 'Activation unexpectedly accepted a symlinked pstack configuration' >&2
  exit 1
fi
test -L "$models"
rm "$models"
cp "$TMPDIR/symlink-models" "$models"

printf -- '[]\n---\n[]\n' > "$acp"
cp "$acp" "$TMPDIR/invalid"
if bash "$activate"; then
  echo 'Activation unexpectedly accepted multiple YAML documents' >&2
  exit 1
fi
cmp "$acp" "$TMPDIR/invalid"
