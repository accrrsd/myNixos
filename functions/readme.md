# functions

Shared Nix helper functions used across modules in this configuration repository.

## Contents

```text
functions/
└── getPkgFromStr.nix
```

## `getPkgFromStr.nix`

Resolves a package attribute from `pkgs` given a dot-separated string path.

### Signature

```nix
{ lib, pkgs }:
{ pkgString, strict ? true }:
```

### Behavior

- Splits `pkgString` on `.` using `lib.splitString`.
- Strips a leading `pkgs.` prefix if present so both `"foo.bar"` and `"pkgs.foo.bar"` work.
- Looks up the attribute path in `pkgs` with `lib.attrByPath`.
- When `strict` is `true` (default), throws an error if `pkgString` is null/empty or the package is not found.
- When `strict` is `false`, returns `null` instead of throwing.

### Example

```nix
let
  getPkgFromStr = import ../functions/getPkgFromStr.nix { inherit lib pkgs; };
  pkg = getPkgFromStr {
    pkgString = "pkgs.vanilla-dmz";
    strict = false;
  };
in
  pkg
```

## Consumers

- `user-modules/0_legacy/stylix.nix` imports `getPkgFromStr.nix` to resolve the cursor package from a configured string (`maybeCursorPkg`).

## Related

- [Root README](../readme.md)
- [scripts/](../scripts/readme.md)
- [src/](../src/readme.md)
