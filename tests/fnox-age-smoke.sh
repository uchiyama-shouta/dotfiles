#!/usr/bin/env bash
set -euo pipefail

export HOME="$TMPDIR/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"
unset FNOX_AGE_KEY FNOX_AGE_KEY_FILE FNOX_CONFIG_DIR FNOX_PROFILE FNOX_NO_DEFAULTS FNOX_IF_MISSING ARONA_API_KEY FNOX_DAEMON

config_dir="$XDG_CONFIG_HOME/fnox"
config="$config_dir/config.toml"
key="$config_dir/age.txt"
mkdir -p "$config_dir"
chmod 700 "$config_dir"

age-keygen -o "$key" 2>/dev/null
chmod 600 "$key"
recipient="$(age-keygen -y "$key")"

cat > "$config" <<EOF
default_provider = "age"
env = "exec"
if_missing = "error"

[providers.age]
type = "age"
recipients = ["$recipient"]
EOF
chmod 600 "$config"

value='arona-harness-dummy-value'
printf '%s\n' "$value" |
  fnox -c "$config" -P arona-harness set --global --provider age ARONA_API_KEY > /dev/null

mkdir -p "$TMPDIR/work"
(
  cd "$TMPDIR/work"
  fnox -c "$config" -P arona-harness --no-defaults exec -- bash -e -s <<'EOF'
test "${ARONA_API_KEY:-}" = "arona-harness-dummy-value"
EOF
)
