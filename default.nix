# For use without flakes: the packages, built against the given nixpkgs.
{
  pkgs ? import <nixpkgs> { },
}:

{
  rabbit-ears = pkgs.callPackage ./pkgs/rabbit-ears.nix { };
  rabbit-ears-bin = pkgs.callPackage ./pkgs/rabbit-ears-bin.nix { };
}
