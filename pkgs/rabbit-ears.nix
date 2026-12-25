{
  lib,
  stdenv,
  buildGoModule,
  buildNpmPackage,
  fetchFromGitHub,
  nodejs_24,
  makeWrapper,
  versionCheckHook,
  ffmpeg-headless,
  coreutils,
  procps,
  avahi,
}:

let
  sources = lib.importJSON ../sources.json;
in
buildGoModule (finalAttrs: {
  pname = "rabbit-ears";
  inherit (sources) version;

  src = fetchFromGitHub {
    owner = "rabbitears-media";
    repo = "server";
    tag = "v${finalAttrs.version}";
    hash = sources.srcHash;
  };

  # The web client and admin, which the binary embeds.
  passthru.web = buildNpmPackage {
    pname = "rabbit-ears-web";
    inherit (finalAttrs) version src;
    sourceRoot = "${finalAttrs.src.name}/web";
    nodejs = nodejs_24;
    inherit (sources) npmDepsHash;
    installPhase = ''
      runHook preInstall
      cp -r dist $out
      runHook postInstall
    '';
  };

  modRoot = "server";
  # go-open-source reads module licenses from the module cache, which only a
  # proxy vendor keeps.
  proxyVendor = true;
  inherit (sources) vendorHash;
  # preBuild needs the modules this derivation downloads.
  overrideModAttrs = _: { preBuild = ""; };

  subPackages = [ "cmd/rabbit-ears" ];
  env.CGO_ENABLED = 0;
  ldflags = [
    "-s"
    "-w"
  ];

  nativeBuildInputs = [ makeWrapper ];

  # As the server's `make build`, without regenerating the committed API code.
  preBuild = ''
    cp -r ${finalAttrs.passthru.web}/. internal/webui/site/
    chmod -R u+w internal/webui/site
    go run ./cmd/go-open-source -merge internal/webui/site/admin/open-source.json ./cmd/rabbit-ears
  '';

  # The server's suites need ffmpeg, fixtures and the network; the NixOS test
  # covers the package.
  doCheck = false;

  # ffmpeg, ffprobe and nice serve playback, pkill reaps orphaned encoders,
  # avahi-publish-service advertises the server over Bonjour.
  postFixup = ''
    wrapProgram $out/bin/rabbit-ears --prefix PATH : ${
      lib.makeBinPath (
        [
          ffmpeg-headless
          coreutils
        ]
        ++ lib.optionals stdenv.hostPlatform.isLinux [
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
    # The server reads host facts on Linux and macOS alone.
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
