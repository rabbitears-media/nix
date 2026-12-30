{
  description = "The Rabbit Ears media server for Nix and NixOS";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      overlays.default = import ./overlay.nix;

      packages = forAllSystems (
        pkgs:
        let
          own = self.overlays.default pkgs pkgs;
        in
        {
          inherit (own) rabbit-ears rabbit-ears-bin;
          default = own.rabbit-ears;
        }
      );

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          meta.description = "Run the Rabbit Ears media server";
          program = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.rabbit-ears;
        };
      });

      # The module with this flake's package as its default.
      nixosModules = {
        rabbit-ears =
          { pkgs, ... }:
          {
            imports = [ ./modules/rabbit-ears.nix ];
            services.rabbit-ears.package =
              lib.mkDefault
                self.packages.${pkgs.stdenv.hostPlatform.system}.rabbit-ears;
          };
        default = self.nixosModules.rabbit-ears;
      };

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);

      checks = forAllSystems (
        pkgs:
        {
          inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) rabbit-ears rabbit-ears-bin;
          lint =
            pkgs.runCommand "lint"
              {
                nativeBuildInputs = [
                  pkgs.nixfmt
                  pkgs.statix
                  pkgs.deadnix
                ];
              }
              ''
                cd ${self}
                nixfmt --check $(find . -name '*.nix')
                statix check .
                deadnix --fail .
                touch $out
              '';
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (
          let
            vm =
              args:
              import ./tests/rabbit-ears.nix (
                {
                  inherit pkgs;
                  module = self.nixosModules.rabbit-ears;
                }
                // args
              );
            own = self.packages.${pkgs.stdenv.hostPlatform.system};
          in
          {
            vm = vm { package = own.rabbit-ears; };
            # The other package, with a data folder the sandbox would hide and
            # a port that needs a capability.
            vm-bin = vm {
              package = own.rabbit-ears-bin;
              dataDir = "/home/rabbit-ears";
              port = 80;
            };
          }
        )
      );
    };
}
