@./README.md

- The server's source is the `rabbitears-media/server` repository; read it,
  not this one, for what the server needs at run time (environment, tools it
  runs, ports).
- `sources.json` is written by `scripts/update.sh`; never edit its hashes by
  hand.
- Both packages wrap the same tools onto the server's `PATH`; a change to one
  wrapper goes in the other.
- Keep `pkgs/` and `modules/` in nixpkgs style (`finalAttrs`, `meta`,
  `mkPackageOption`), so either could move to nixpkgs as is.
- Format with `make format` and check with `make test` before pushing.
