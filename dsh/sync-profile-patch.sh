target=$1
export DSH_PROFILE_PATCH_TEMPLATE=$2
profile=$3
source=$target

if [[ -L "$target" || ( -e "$target" && ! -f "$target" ) ]]; then
  printf 'DSH patch must be a regular file: %s\n' "$target" >&2
  exit 1
fi
if [[ ! -e "$target" ]]; then
  source=/dev/null
fi
if ! yq eval-all -e '[.] | ((length == 1) and all_c(tag == "!!seq" or tag == "!!null"))' "$source" >/dev/null; then
  printf 'Expected a single YAML sequence in %s\n' "$target" >&2
  exit 1
fi

dir=$(dirname -- "$target")
mkdir -p -- "$dir"
next=$(mktemp "$dir/.dotfiles-patch.XXXXXX")
trap 'rm -f -- "$next"' EXIT
# The variables in the expression belong to yq.
# shellcheck disable=SC2016
yq '
  load(strenv(DSH_MODEL_PATCH_TEMPLATE)) as $models |
  load(strenv(DSH_PROFILE_PATCH_TEMPLATE)) as $profile |
  (. // []) as $local |
  $local + [($models + $profile)[] | .id as $id | select($local | any_c(.id == $id) | not)] |
  (.[] | select(.id == "llm-pi-ai") | .config.providers) |=
    (($models[] | select(.id == "llm-pi-ai") | .config.providers) + (. // {}))
' "$source" > "$next"

case "$profile" in
  web)
    yq -i '(.[] | select(.id == "session-log-deepseek") | .config.enabled) = false' "$next"
    ;;
  acp)
    # shellcheck disable=SC2016
    yq -i '
      load(strenv(DSH_PROFILE_PATCH_TEMPLATE)) as $template |
      (.[] | select(.id == "acp") | .inject) |= ((. // []) + $template[0].inject | unique)
    ' "$next"
    ;;
esac

dsh_home=$(dirname -- "$(dirname -- "$dir")")
manifest=$dir/package.json
if [[ -f "$manifest" ]] && yq -e '.dependencies["dsh-pstack"] != null' "$manifest" >/dev/null; then
  if [[ ! -e "$dsh_home/pstack-models.mdc" ]]; then
    cp --update=none --no-preserve=mode -- "$DSH_PSTACK_MODELS_TEMPLATE" "$dsh_home/pstack-models.json"
  fi
  if [[ "$profile" == acp ]]; then
    # shellcheck disable=SC2016
    yq -i '
      ([.[].id] + [.[] | select(has("insert")) | .insert[].id]) as $ids |
      . + [load(strenv(DSH_PSTACK_PATCH_TEMPLATE))[] | select($ids | contains(["agent-preset-registry"]) | not)] |
      (.[] | select(.id == "acp") | .inject) |= ((. // []) + ["agentPresets", "pstackPotetoMode"] | unique)
    ' "$next"
  fi
fi

if ! cmp -s -- "$source" "$next"; then
  mv -T -- "$next" "$target"
fi
