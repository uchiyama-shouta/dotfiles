{
  config,
  lib,
  pkgs,
  ...
}:
let
  dsh = import ./launcher.nix { inherit pkgs; };
  yq = lib.getExe pkgs.yq-go;
  profilePatch = "${config.home.homeDirectory}/.dsh/profiles/web/cordis.patch.yml";
in
{
  home.packages = [ dsh ];

  home.activation.dshSessionLog = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    dsh_patch=${lib.escapeShellArg profilePatch}
    if [[ ! -e "$dsh_patch" && ! -L "$dsh_patch" ]]; then
      run ${pkgs.coreutils}/bin/install -Dm600 ${./web.patch.yml} "$dsh_patch"
    else
      ${yq} -e 'tag == "!!seq" or tag == "!!null"' "$dsh_patch" >/dev/null
      if [[ "$(${yq} 'any_c(.id == "session-log-deepseek")' "$dsh_patch")" == true ]]; then
        run ${yq} -i '(.[] | select(.id == "session-log-deepseek") | .config.enabled) = false' "$dsh_patch"
      else
        run ${yq} -i '(. // []) + load("${./web.patch.yml}")' "$dsh_patch"
      fi
    fi
  '';
}
