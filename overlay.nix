final: _prev: {
  rabbit-ears = final.callPackage ./pkgs/rabbit-ears.nix { };
  rabbit-ears-bin = final.callPackage ./pkgs/rabbit-ears-bin.nix { };
}
