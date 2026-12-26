# Solaar blocked by hid-parser and flit-core 4

## Overview

On 2026-12-26, the update gate stopped the update of `nixos-unstable` from 2026-11-17 (`0490633`)
to 2026-12-24 (`cdaea04`): the Python package hid-parser failed to build.

```text
ERROR Unmet dependencies ...
  flit_core<4,>=3.2
    wanted: <4,>=3.2
    found: 4.2.0
```

nixpkgs moved flit-core from 3.12.0 to 4.2.0, and hid-parser 0.1.0 declares `flit_core<4` as its
build backend. Solaar depends on hid-parser. `hardware.logitech.wireless.enable` installs
`logitech-udev-rules`, which nixpkgs defines as `solaar.udev`, so the failure reached the udev
rules and the system, besides the Solaar of the user packages.

| Component | Version |
| --- | --- |
| `nixos-unstable` | 2026-12-24, `cdaea04` |
| flit-core | 4.2.0 |
| hid-parser | 0.1.0, `flit_core<4` |

Cause: a package failure upstream, not a change of the configuration.

Decision: `solaar` is pinned to `0490633`, the revision before the update, through
`custom.packagePins` in `hosts/hephaestus/default.nix`. `logitech-udev-rules` reads `solaar` from
the final package set, so the pin covers it too; hid-parser, nested in `python3Packages`, cannot
be pinned itself.

Exit condition: remove the pin once nixpkgs pull request 607160 reaches `nixos-unstable`.

## How to check whether the pin can go

1. Ask GitHub whether the merge commit of the pull request is an ancestor of the channel.

   ```bash
   curl -s https://api.github.com/repos/NixOS/nixpkgs/compare/b9fded5a...nixos-unstable | jq -r .status
   ```

   `behind` means the channel does not carry the fix yet; `ahead` or `identical` means it does.

2. Remove `custom.packagePins.solaar` from `hosts/hephaestus/default.nix`, run the update gate,
   and record the date and the nixpkgs revision of the removal in the Overview of this file.

## Reference

| Source | Content |
| --- | --- |
| [nixpkgs issue 607147](https://github.com/NixOS/nixpkgs/issues/607147) | The failure, closed on 2026-12-26 |
| [nixpkgs pull request 607160](https://github.com/NixOS/nixpkgs/pull/607160) | Relaxes the flit-core bound, merged in `master` on 2026-12-26 as `b9fded5` |
| [Update gate](../operations/update-gate.md) | The run that found the failure and how a pin is declared |
