dsh_home=$1
profile=$2
case "$profile" in
  web|acp) ;;
  *) printf 'Unsupported pstack profile: %s\n' "$profile" >&2; exit 1 ;;
esac

manifest=$dsh_home/profiles/$profile/package.json
if [[ ! -f "$manifest" ]] || ! jaq -e '.dependencies["dsh-pstack"] != null' "$manifest" >/dev/null; then
  exit 0
fi

umask 077
exec 9>"$dsh_home/.dotfiles-pstack.lock"
flock 9
patch=$dsh_home/profiles/$profile/cordis.patch.yml
models=$dsh_home/pstack-models.json
settings=$dsh_home/pstack-settings.json
for target in "$patch" "$models" "$settings"; do
  if [[ -L "$target" || ( -e "$target" && ! -f "$target" ) ]]; then
    printf 'pstack configuration must be a regular file: %s\n' "$target" >&2
    exit 1
  fi
done
if [[ -e "$dsh_home/pstack-models.mdc" && ! -e "$models" ]]; then
  printf 'Start DSH once to migrate pstack-models.mdc before initializing pstack.\n' >&2
  exit 1
fi

next=$(mktemp -d "$dsh_home/.dotfiles-pstack.XXXXXX")
trap 'rm -rf -- "$next"' EXIT
source_patch=$patch
if [[ ! -e "$patch" ]]; then source_patch=/dev/null; fi
if ! yq eval-all -e '[.] | ((length == 1) and all_c(tag == "!!seq" or tag == "!!null"))' "$source_patch" >/dev/null; then
  printf 'Expected a single YAML sequence in %s\n' "$patch" >&2
  exit 1
fi
export DSH_PSTACK_PROFILE=$profile
# The variables in the expression belong to yq.
# shellcheck disable=SC2016
yq '
  (load(strenv(DSH_PSTACK_PATCH_TEMPLATE)) | map(select(strenv(DSH_PSTACK_PROFILE) == "acp" or .id == "agent-team"))) as $template |
  (. // []) as $local |
  ([$local[].id] + [$local[] | select(has("insert")) | .insert[].id]) as $ids |
  ($local + [$template[] | select(has("id")) | .id as $id | select($ids | contains([$id]) | not)]) |
  (.[] | select(.id == "agent-team") | .config.defaultEnabled) = false |
  (.[] | select(.id == "acp" and strenv(DSH_PSTACK_PROFILE) == "acp") | .inject) |=
    ((. // []) + ($template[] | select(.id == "acp") | .inject) | unique) |
  [$template[] | select(has("insert")) | .insert[] | .id as $id | select($ids | contains([$id]) | not)] as $missing |
  . + ([{"insert": $missing}] | map(select(.insert | length > 0)))
' "$source_patch" > "$next/patch"

if [[ -e "$models" ]]; then
  jaq -s -e 'length == 1 and (.[0] | .version == 2 and (.roles | type == "object"))' "$models" >/dev/null
  # shellcheck disable=SC2016
  jaq --slurpfile template "$DSH_PSTACK_MODELS_TEMPLATE" '.roles = ($template[0].roles + .roles)' "$models" > "$next/models"
else
  jaq '.' "$DSH_PSTACK_MODELS_TEMPLATE" > "$next/models"
fi
if [[ -e "$settings" ]]; then
  jaq -s -e 'length == 1 and (.[0] | type == "object" and .version == 1)' "$settings" >/dev/null
  jaq '.potetoDefault = false' "$settings" > "$next/settings"
else
  printf '{"version":1,"potetoDefault":false}\n' | jaq '.' > "$next/settings"
fi

for entry in patch models settings; do
  case "$entry" in
    patch) target=$patch ;;
    models) target=$models ;;
    settings) target=$settings ;;
  esac
  if ! cmp -s -- "$next/$entry" "$target"; then
    chmod 600 "$next/$entry"
    mv -T -- "$next/$entry" "$target"
  fi
done
