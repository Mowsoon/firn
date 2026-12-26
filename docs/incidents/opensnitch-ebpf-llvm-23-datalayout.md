# OpenSnitch eBPF module rejected by LLVM 23

## Overview

On 2026-12-26, the update gate stopped the update of `nixos-unstable` from 2026-11-17 (`0490633`)
to 2026-12-24 (`cdaea04`): the eBPF module of OpenSnitch failed to build for kernel 7.3.11.

```text
llc -march=bpf -mcpu=generic -filetype=obj -o opensnitch-dns.o opensnitch-dns.bc
LLVM ERROR: Can't create a MachineFunction using a Module with a Target-incompatible DataLayout attached
```

The Makefile of `ebpf_prog` compiles with `clang -emit-llvm` for the host, so the bitcode carries
the x86_64 DataLayout, then lowers it with `llc -march=bpf`. LLVM 23, the default `llvmPackages`
since this update, rejects the mismatch that LLVM 21 accepted. Hydra fails on the same derivation
since 2026-12-24; its last success, with kernel 7.3.9, was built with LLVM 21.1.8. The daemon
loads the module from `Ebpf.ModulesPath`, so the failure reached its configuration and the system.

| Component | Version |
| --- | --- |
| `nixos-unstable` | 2026-12-24, `cdaea04` |
| Default LLVM | 23.1.7, 21.1.8 before the update |
| `opensnitch_ebpf` | 1.8.0 for linux-zen 7.3.11 |

Cause: a package failure upstream, not a change of the configuration. No nixpkgs or OpenSnitch
issue reported it at the time of the update.

Decision: `modules/network/opensnitch.nix` points `services.opensnitch.settings.Ebpf.ModulesPath`
to the same module built with `llvmPackages_21`. `custom.packagePins` cannot take a package of
`boot.kernelPackages`, pinning the kernel set would hold the kernel back, and the `proc` process
monitor would weaken the process attribution of a firewall that denies by default.

Exit condition: remove the override once `linuxKernel.packages.linux_zen.opensnitch-ebpf` builds
with the default LLVM on Hydra for a revision of `nixos-unstable`.

## How to check whether the override can go

1. Open the Hydra job of the module and check that its build for the revision of
   `nixos-unstable` succeeded.

2. Remove `Ebpf.ModulesPath` from `modules/network/opensnitch.nix`, run the update gate, and
   record the date and the nixpkgs revision of the removal in the Overview of this file.

## Reference

| Source | Content |
| --- | --- |
| [Hydra build 358253896](https://hydra.nixos.org/build/358253896) | The failure on `nixpkgs:unstable`, same derivation |
| [Hydra build 357648680](https://hydra.nixos.org/build/357648680) | Last success, kernel 7.3.9, LLVM 21 |
| [Hydra job](https://hydra.nixos.org/job/nixpkgs/unstable/linuxKernel.packages.linux_zen.opensnitch-ebpf.x86_64-linux) | Whether the module builds again |
| [nixpkgs pull request 606154](https://github.com/NixOS/nixpkgs/pull/606154) | Staging round that made LLVM 23 the default |
| [Update gate](../operations/update-gate.md) | The run that found the failure |
