{ pkgs }:
pkgs.writeShellApplication {
  name = "dsh";
  runtimeInputs = [ pkgs.bubblewrap ];
  text = ''
    export DSH_PERMISSION_MODE=workspace-write
    export DSH_TELEMETRY_MODE=DISABLED

    exec ${pkgs.lib.getExe pkgs.dsh} "$@"
  '';
}
