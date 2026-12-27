# Failure drills blocked by the vmTools initrd without libz

## Overview

On 2026-12-26, once the update of `nixos-unstable` from 2026-11-17 (`0490633`) to 2026-12-24
(`cdaea04`) evaluated and built, every failure drill failed before it started: the VM that writes
the disk image of the drill machine could not load a kernel module.

```text
loading kernel modules...
insmod: error while loading shared libraries: libz.so.1: cannot open shared object file
mount: mounting store on /fs/nix/store failed
Kernel panic - not syncing: Attempted to kill init! exitcode=0x0000ff00
```

disko builds the image in a VM started by `vmTools.runInLinuxVM`. Its initrd copies the binaries
of kmod with a fixed list of libraries, libzstd and liblzma. The kmod of this update also links
zlib, which the list does not copy, so `insmod` fails, the 9p and virtio modules stay unloaded and
the store cannot be mounted. The failure hid behind the evaluation errors of the first run of the
update, and showed once they were fixed. The system itself builds; only the drills are blocked.

| Component | Version |
| --- | --- |
| `nixos-unstable` | 2026-12-24, `cdaea04` |
| kmod | 34.2, linked with zlib |
| Fixed in | nixpkgs pull request 607347, merged in `master` on 2026-12-25 as `21508d9` |

Cause: a regression of `vmTools` upstream. Pull request 607347 builds its initrd with
`makeInitrdNG`, which copies the libraries that the binaries need instead of a fixed list.

Decision: wait. The update was not to be applied while the drills cannot run: the kernel moves from
7.3.4 to 7.3.11, and the drills are the only test that boots it. The pull request has reached
`nixos-unstable-small` but not yet `nixos-unstable`.

On 2026-12-26, a run of the gate on the working tree, with the lock of 2026-12-24, failed the same
way. The generation of that lock had been activated without a reboot, which left the NVIDIA
libraries 620.85.02 on the kernel module 595.112.07 and broke every new NVML client. The machine
was therefore rebooted onto 7.3.11 the same evening, before the drills could run, and booted
normally. The drills of this lock remain to be run. The revision `08188e7` of
`nixos-unstable-small` carries the fix, but not the fix of the Solaar pin.

Exit condition: `nixos-unstable` contains pull request 607347. Run the update gate again; the
drills must pass before the next update is applied.

## How to check whether nixos-unstable carries the fix

1. Ask GitHub whether the merge commit of the pull request is an ancestor of the channel.

   ```bash
   curl -s https://api.github.com/repos/NixOS/nixpkgs/compare/21508d947231c28e50f6fb6f302aa0b080127aae...nixos-unstable | jq -r .status
   ```

   `behind` means the channel does not carry the fix yet; `ahead` or `identical` means it does.

2. Run the update gate again and check that the `check` phase passes.

## Reference

| Source | Content |
| --- | --- |
| [nixpkgs pull request 607347](https://github.com/NixOS/nixpkgs/pull/607347) | `vmTools: build the initrd with makeInitrdNG` |
| [Failure drills](../operations/failure-drills.md) | The drill machine and its disk image |
| [Update gate](../operations/update-gate.md) | The run that found the failure |
