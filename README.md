# Rabbit Ears for Nix
A Nix flake that packages the [Rabbit Ears] media server and runs it as a
NixOS service.

------------------------------------------------------------------------
## What
- `packages.<system>.rabbit-ears` (also `default`): the server built from the
  source of its release, the web client embedded as the server's own `make
  build` does.
- `packages.<system>.rabbit-ears-bin`: the release's prebuilt binary; nothing
  to compile.
- Both wrap the binary so the server finds `ffmpeg` and `ffprobe` (nixpkgs'
  `ffmpeg-headless`, with libx264 and libx265) and `nice`, and on Linux
  `pkill` and `avahi-publish-service`.
  `override { ffmpeg-headless = pkgs.ffmpeg-full; }` swaps the ffmpeg.
- `nixosModules.rabbit-ears` (also `default`): `services.rabbit-ears`.
- `overlays.default`: adds both packages to nixpkgs.
- `apps.default`: runs the server.

Systems: `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`.

------------------------------------------------------------------------
## Running
Run the server on port 8477, its database in the user's config folder:
```sh
nix run github:rabbitears-media/nix
```

The server reads its settings from the environment:
- `RABBIT_EARS_PORT`: the TCP port, and the UDP port of LAN discovery;
  default `8477`.
- `RABBIT_EARS_DB`: the SQLite database; default `Rabbit Ears/rabbit-ears.db`
  in the user's config folder.
- `RABBIT_EARS_DATA`: metadata cache, images, thumbnails and transcodes;
  default beside the database.
- `RABBIT_EARS_URL`: the address the server is reached at from outside its
  network, such as `https://media.example.com`.
- `RABBIT_EARS_TMDB_KEY`: a TMDB key, until one is saved in Settings.

------------------------------------------------------------------------
## NixOS
Add the flake's module, enable the service and open the browser at port 8477
for first run:
```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.rabbit-ears.url = "github:rabbitears-media/nix";
  inputs.rabbit-ears.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    { nixpkgs, rabbit-ears, ... }:
    {
      nixosConfigurations.media = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          ./configuration.nix
          rabbit-ears.nixosModules.default
          {
            services.rabbit-ears = {
              enable = true;
              openFirewall = true;
              avahi = true;
              mediaDirs = [ "/srv/media" ];
              environment.RABBIT_EARS_URL = "https://media.example.com";
              environmentFile = "/run/secrets/rabbit-ears.env";
            };
          }
        ];
      };
    };
}
```

`services.rabbit-ears` options:
- `enable`, `package` (`rabbit-ears` from this flake by default; set it to
  `rabbit-ears-bin` for the prebuilt binary).
- `port`: default `8477`. `openFirewall` opens it over TCP and UDP.
- `dataDir`: default `/var/lib/rabbit-ears`, which holds the database and all
  the server's data; another folder is created for the user and mounted into
  the sandbox. The service waits for the mounts holding it and `mediaDirs`.
- `user`, `group`: default `rabbit-ears`, created when left at the default.
- `mediaDirs`: library folders made visible to the service, read-only. The
  service's sandbox makes the whole file system read-only and hides `/home`,
  so a library under `/home` must be listed here. The user or group must still
  be able to read the files, for example with
  `users.users.rabbit-ears.extraGroups = [ "media" ];`.
- `environment`: extra variables, such as `RABBIT_EARS_URL`; `port` and
  `dataDir` set the port, database and data variables.
- `environmentFile`: variables kept out of the Nix store, such as
  `RABBIT_EARS_TMDB_KEY`.
- `avahi`: run `avahi-daemon` with service publishing, so Apple clients and
  others that browse Bonjour find the server.

------------------------------------------------------------------------
## Without flakes
`default.nix` builds the packages against the `<nixpkgs>` given, and
`overlay.nix` and `modules/rabbit-ears.nix` serve a NixOS configuration:
```nix
{ pkgs, ... }:
let
  rabbit-ears = builtins.fetchTarball "https://github.com/rabbitears-media/nix/archive/main.tar.gz";
in
{
  imports = [ "${rabbit-ears}/modules/rabbit-ears.nix" ];
  nixpkgs.overlays = [ (import "${rabbit-ears}/overlay.nix") ];
  services.rabbit-ears.enable = true;
}
```

`nix-build https://github.com/rabbitears-media/nix/archive/main.tar.gz -A
rabbit-ears` builds the package alone.

------------------------------------------------------------------------
## Building
- Nix with flakes. `make help` lists the targets; `make test` runs every check
  CI runs for the system: both packages, nixfmt, statix and deadnix, and on
  Linux the NixOS VM test, which needs KVM.
- `sources.json` pins the server release: its version and the hashes of its
  source, npm and Go dependencies and release archives. `make update` points
  it at the latest release, `make update VERSION=<version>` at another.
- The `update` workflow does so hourly once a new release is out, updates
  `flake.lock` weekly, and pushes either to `main` once `make test` passes.
  A release whose update fails opens an issue, and the hourly run skips that
  release until the issue is closed.

------------------------------------------------------------------------
## Repository
- `flake.nix` the outputs; `overlay.nix` and `default.nix` the same packages
  for use without flakes.
- `pkgs/` the packages, `modules/` the NixOS module, `tests/` the VM test.
- `scripts/` the update tooling.


------------------------------------------------------------------------
*End of README*

[Rabbit Ears]: https://github.com/rabbitears-media/server
