#!/usr/bin/env bash
set -euo pipefail

export HOME="$TMPDIR/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"
unset FNOX_AGE_KEY FNOX_AGE_KEY_FILE FNOX_CONFIG_DIR FNOX_PROFILE FNOX_NO_DEFAULTS FNOX_IF_MISSING ARONA_API_KEY FNOX_DAEMON

test "$(fnox --version)" = "fnox ${FNOX_VERSION}"
test "$(age --version)" = "v${AGE_VERSION}"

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

[secrets]
TOP_LEVEL_DEFAULT = { default = "top-level-dummy-value" }
EOF
chmod 600 "$config"

work_a="$TMPDIR/work-a"
work_b="$TMPDIR/work-b"
decoy_recipient='age1ql3z7hjy54pw3hyww5ayyfg7zqgvc7w3j2elw8zmrj2kg5sfn9aqmcac8p'
for dir in "$work_a" "$work_b"; do
  mkdir -p "$dir"
  cat > "$dir/fnox.toml" <<EOF
default_provider = "age"

[providers.age]
type = "age"
recipients = ["$decoy_recipient"]

[profiles.arona-harness.secrets]
ARONA_API_KEY = { default = "decoy-local-value" }
EOF
done
cp "$work_a/fnox.toml" "$TMPDIR/work-a-local-before"
cp "$work_b/fnox.toml" "$TMPDIR/work-b-local-before"

value_one='first-dummy-value'
value_two='second-dummy-value-longer'
marker_file="$TMPDIR/child-started"

printf '%s\n' "$value_one" |
  (cd "$work_a" && fnox -c "$config" -P arona-harness set --global --provider age ARONA_API_KEY) > /dev/null
if grep -Fq "$value_one" "$config"; then
  echo 'fnox wrote the plaintext test value to the config' >&2
  exit 1
fi
grep -Fq 'provider = "age"' "$config"

check_exec() {
  local dir=$1 expected=$2
  (
    cd "$dir"
    # shellcheck disable=SC2016
    EXPECTED_VALUE="$expected" fnox -c "$config" -P arona-harness --no-defaults \
      exec -- bash -e -c '
        test "${ARONA_API_KEY:-}" = "$EXPECTED_VALUE"
        test -z "${TOP_LEVEL_DEFAULT:-}"
        test -z "${FNOX_AGE_KEY:-}"
        test -z "${FNOX_AGE_KEY_FILE:-}"
      '
  )
}

check_exec "$work_a" "$value_one"
check_exec "$work_b" "$value_one"

printf '%s\n' "$value_two" |
  (cd "$work_b" && fnox -c "$config" -P arona-harness set --global --provider age ARONA_API_KEY) > /dev/null
if grep -Fq "$value_two" "$config"; then
  echo 'fnox wrote the updated plaintext test value to the config' >&2
  exit 1
fi
check_exec "$work_a" "$value_two"
check_exec "$work_b" "$value_two"

(
  cd "$work_a"
  # shellcheck disable=SC2016
  EXPECTED_VALUE="$value_two" fnox -c "$config" -P arona-harness exec -- bash -e -c '
    test "${ARONA_API_KEY:-}" = "$EXPECTED_VALUE"
    test "${TOP_LEVEL_DEFAULT:-}" = "top-level-dummy-value"
  '
)

export_output="$(
  cd "$work_a"
  fnox -c "$config" -P arona-harness --no-defaults export
)"
if grep -Fq 'ARONA_API_KEY' <<< "$export_output"; then
  echo 'env = exec secret unexpectedly appeared in export output' >&2
  exit 1
fi

mv "$key" "$key.missing"
if (
  cd "$work_a"
  fnox -c "$config" -P arona-harness --no-defaults exec -- \
    touch "$marker_file"
) > /dev/null 2> "$TMPDIR/missing-identity.log"; then
  mv "$key.missing" "$key"
  echo 'fnox exec succeeded without the age identity' >&2
  exit 1
fi
mv "$key.missing" "$key"
test ! -e "$marker_file"

fnox -c "$config" -P arona-harness remove --global ARONA_API_KEY > /dev/null
if grep -Fq 'ARONA_API_KEY' "$config"; then
  echo 'fnox remove left the secret in the config' >&2
  exit 1
fi
(
  cd "$work_a"
  # shellcheck disable=SC2016
  fnox -c "$config" -P arona-harness --no-defaults exec -- bash -e -c 'test -z "${ARONA_API_KEY:-}"'
)

cmp "$work_a/fnox.toml" "$TMPDIR/work-a-local-before"
cmp "$work_b/fnox.toml" "$TMPDIR/work-b-local-before"
