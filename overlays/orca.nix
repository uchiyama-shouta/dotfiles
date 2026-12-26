final: _prev:
let
  pname = "orca-ide";
  version = "1.4.313";
  src = final.fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-linux.AppImage";
    hash = "sha256-KA0Pv353khzZI7EFKMAoGlQV09sVuaO/qFgpcYBkSP8=";
  };
  appimageContents = final.appimageTools.extract {
    inherit pname version src;
  };
in
{
  orca-ide = final.appimageTools.wrapType2 {
    inherit pname version src;
    extraPkgs = pkgs: [
      pkgs.libGL
    ];
    extraInstallCommands = ''
      install -Dm644 ${appimageContents}/orca-ide.desktop $out/share/applications/orca-ide.desktop
      substituteInPlace $out/share/applications/orca-ide.desktop \
        --replace-fail 'Exec=AppRun' 'Exec=orca-ide'
      cp -r ${appimageContents}/usr/share/icons $out/share/
    '';
    meta = {
      description = "Orca: desktop application for parallel coding agents";
      homepage = "https://github.com/stablyai/orca";
      license = final.lib.licenses.mit;
      mainProgram = "orca-ide";
      platforms = [ "x86_64-linux" ];
    };
  };
}
