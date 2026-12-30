{
  config,
  lib,
  pkgs,
  ...
}:
let
  versions = import ./versions.nix;
  dsh = import ./launcher.nix { inherit pkgs; };
  syncProfilePatch = pkgs.writeShellApplication {
    name = "dsh-sync-profile-patch";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.yq-go
    ];
    runtimeEnv = {
      DSH_MODEL_PATCH_TEMPLATE = "${./models.patch.yml}";
      DSH_PSTACK_PATCH_TEMPLATE = "${./pstack.patch.yml}";
      DSH_PSTACK_MODELS_TEMPLATE = "${./pstack-models.json}";
    };
    text = builtins.readFile ./sync-profile-patch.sh;
  };
  installChatgpt = pkgs.writeShellApplication {
    name = "dsh-install-chatgpt";
    text = ''
      for profile in web acp; do
        ${lib.getExe dsh} plugin --profile "$profile" add dsh-plugin-chatgpt@${versions.chatgptPlugin} --save-exact
      done
    '';
  };
  installPstack = pkgs.writeShellApplication {
    name = "dsh-install-pstack";
    text = ''
      dsh_home="''${DSH_HOME:-$HOME/.dsh}"
      for profile in web acp; do
        ${lib.getExe dsh} plugin --profile "$profile" add dsh-pstack@${versions.pstackPlugin} --save-exact
        case "$profile" in
          web) profile_patch=${./web.patch.yml} ;;
          acp) profile_patch=${./acp.patch.yml} ;;
        esac
        ${lib.getExe syncProfilePatch} "$dsh_home/profiles/$profile/cordis.patch.yml" "$profile_patch" "$profile"
      done
    '';
  };
  profiles = "${config.home.homeDirectory}/.dsh/profiles";
in
{
  home = {
    packages = [
      dsh
      installChatgpt
      installPstack
    ];

    file.".dsh/AGENTS.md".source = ../agents/AGENTS.md;

    activation.dshProfilePatches = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe syncProfilePatch} ${lib.escapeShellArg "${profiles}/web/cordis.patch.yml"} ${./web.patch.yml} web
      run ${lib.getExe syncProfilePatch} ${lib.escapeShellArg "${profiles}/acp/cordis.patch.yml"} ${./acp.patch.yml} acp
    '';
  };
}
