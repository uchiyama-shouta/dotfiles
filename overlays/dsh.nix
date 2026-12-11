final: _prev:
let
  version = "0.2.2-rc.5";
  # DSH's native module loader requires the official Node.js build.
  node = final.stdenv.mkDerivation (finalAttrs: {
    pname = "dsh-node";
    version = "24.21.0";
    src = final.fetchurl {
      url = "https://nodejs.org/dist/v${finalAttrs.version}/node-v${finalAttrs.version}-linux-x64.tar.xz";
      sha256 = "fd8e59d5a511510f6a298afb548f18c7d2b1be404d8b4a27d94fbe49f56cb2d6";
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
      exec npx --yes --package=@deepseek-ai/dsh@${version} -- dsh "$@"
    '';
  };
}
