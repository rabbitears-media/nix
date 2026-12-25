{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  versionCheckHook,
  ffmpeg-headless,
  coreutils,
  procps,
  avahi,
}:

let
  sources = lib.importJSON ../sources.json;
  inherit (stdenvNoCC.hostPlatform) system;
  platforms = {
    x86_64-linux = "linux-amd64";
    aarch64-linux = "linux-arm64";
    aarch64-darwin = "darwin-arm64";
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rabbit-ears-bin";
  inherit (sources) version;

  src = fetchurl {
    url = "https://github.com/rabbitears-media/server/releases/download/v${finalAttrs.version}/rabbit-ears-server-v${finalAttrs.version}-${
      platforms.${system} or (throw "rabbit-ears: unsupported system ${system}")
    }.tar.gz";
    hash = sources.binaries.${system};
  };

  nativeBuildInputs = [ makeWrapper ];

  # The macOS binary is signed; stripping would void its signature.
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 rabbit-ears $out/bin/rabbit-ears
    runHook postInstall
  '';

  # ffmpeg, ffprobe and nice serve playback, pkill reaps orphaned encoders,
  # avahi-publish-service advertises the server over Bonjour.
  postFixup = ''
    wrapProgram $out/bin/rabbit-ears --prefix PATH : ${
      lib.makeBinPath (
        [
          ffmpeg-headless
          coreutils
        ]
        ++ lib.optionals stdenvNoCC.hostPlatform.isLinux [
          procps
          avahi
        ]
      )
    }
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;
  versionCheckProgramArg = "--version";

  meta = {
    description = "Self-hosted media server for movies, TV, music and YouTube videos";
    homepage = "https://github.com/rabbitears-media/server";
    changelog = "https://github.com/rabbitears-media/server/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "rabbit-ears";
    platforms = builtins.attrNames platforms;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
