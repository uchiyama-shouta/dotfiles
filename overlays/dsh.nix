final: _prev:
let
  versions = import ../dsh/versions.nix;
  # DSH's native module loader requires the official Node.js build.
  node = final.stdenv.mkDerivation (finalAttrs: {
    pname = "dsh-node";
    version = versions.nodejs;
    src = final.fetchurl {
      url = "https://nodejs.org/dist/v${finalAttrs.version}/node-v${finalAttrs.version}-linux-x64.tar.xz";
      sha256 = "6c172a9ab6718f7b801fb5a7bd486af2ee5e32758086a04b84fcce2aa77095e6";
    };
    nativeBuildInputs = [
      final.makeWrapper
      final.patchelf
    ];
    dontBuild = true;
    dontPatchELF = true;
    dontStrip = true;
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/bin" "$out/lib"
      cp -a bin/node bin/npm bin/npx "$out/bin/"
      cp -a lib/node_modules "$out/lib/"
      # Rewriting this binary's RUNPATH with patchelf makes it crash.
      patchelf --set-interpreter ${final.stdenv.cc.bintools.dynamicLinker} "$out/bin/node"
      wrapProgram "$out/bin/node" --prefix LD_LIBRARY_PATH : ${
        final.lib.makeLibraryPath [ final.stdenv.cc.cc.lib ]
      }
      runHook postInstall
    '';
  });
in
{
  dsh = final.writeShellApplication {
    name = "dsh";
    runtimeInputs = [
      node
      final.pnpm
    ];
    text = ''
      exec npx --yes --package=@deepseek-ai/dsh@${versions.dsh} -- dsh "$@"
    '';
  };
}
