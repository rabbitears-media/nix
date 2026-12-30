# For use without flakes: the packages, built against the given nixpkgs.
{
  pkgs ? import <nixpkgs> { },
}:

import ./overlay.nix pkgs pkgs
