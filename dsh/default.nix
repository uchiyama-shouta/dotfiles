{
  config,
  lib,
  pkgs,
  ...
}:
let
  dsh = import ./launcher.nix { inherit pkgs; };
  syncProfilePatch = pkgs.writeShellApplication {
    name = "dsh-sync-profile-patch";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.yq-go
    ];
    runtimeEnv.DSH_MODEL_PATCH_TEMPLATE = "${./models.patch.yml}";
    text = builtins.readFile ./sync-profile-patch.sh;
  };
  installChatgpt = pkgs.writeShellApplication {
    name = "dsh-install-chatgpt";
    text = ''
      for profile in web acp; do
        ${lib.getExe dsh} plugin --profile "$profile" add dsh-plugin-chatgpt@0.1.24 --save-exact
      done
    '';
  };
  syncPstack = pkgs.writeShellApplication {
    name = "dsh-sync-pstack";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jaq
      pkgs.util-linux
      pkgs.yq-go
    ];
    runtimeEnv = {
      DSH_PSTACK_PATCH_TEMPLATE = "${./pstack.patch.yml}";
      DSH_PSTACK_MODELS_TEMPLATE = "${./pstack-models.json}";
    };
    text = builtins.readFile ./sync-pstack.sh;
  };
  installPstack = pkgs.writeShellApplication {
    name = "dsh-install-pstack";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      dsh_home="''${DSH_HOME:-$HOME/.dsh}"
      case "$dsh_home" in
        \~) dsh_home="$HOME" ;;
        \~/*) dsh_home="$HOME/''${dsh_home:2}" ;;
      esac
      dsh_home=$(realpath -m -- "$dsh_home")
      for profile in web acp; do
        ${lib.getExe dsh} plugin --profile "$profile" add dsh-pstack@0.5.2 --save-exact
        case "$profile" in
          web) profile_patch=${./web.patch.yml} ;;
          acp) profile_patch=${./acp.patch.yml} ;;
        esac
        ${lib.getExe syncProfilePatch} "$dsh_home/profiles/$profile/cordis.patch.yml" "$profile_patch" "$profile"
        ${lib.getExe syncPstack} "$dsh_home" "$profile"
      done
    '';
  };
  profiles = "${config.home.homeDirectory}/.dsh/profiles";
in
{
  home.packages = [
    dsh
    installChatgpt
    installPstack
  ];

  home.activation.dshProfilePatches = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe syncProfilePatch} ${lib.escapeShellArg "${profiles}/web/cordis.patch.yml"} ${./web.patch.yml} web
    run ${lib.getExe syncProfilePatch} ${lib.escapeShellArg "${profiles}/acp/cordis.patch.yml"} ${./acp.patch.yml} acp
    run ${lib.getExe syncPstack} ${lib.escapeShellArg "${config.home.homeDirectory}/.dsh"} web
    run ${lib.getExe syncPstack} ${lib.escapeShellArg "${config.home.homeDirectory}/.dsh"} acp
  '';
}
