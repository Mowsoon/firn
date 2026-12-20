# Quad9 refuses clients located in France

## Overview

On returning to France from Ireland, name resolution stopped working: every public name failed,
while plain IP traffic still worked. systemd-resolved had only the four Quad9 addresses as global
servers, in strict DNS-over-TLS mode with an empty `FallbackDNS`.

Cause: since 2026-11-24 at 08:00 UTC, Quad9 no longer serves clients that its IP geolocation places
in France, after a Paris court ordered it to block streaming domains on behalf of a sports
broadcaster. Every Quad9 address, over plain DNS and over TLS, answers `REFUSED` with the extended
error 18 (Prohibited). With no other server in the list, resolved had nowhere to go.

resolved handles `REFUSED` without any feature downgrade: `dns_transaction_process_reply` in
`src/resolve/resolved-dns-transaction.c` calls `dns_transaction_limited_retry`, which moves the
scope to the next server as long as the transaction has not tried every server yet. The switch is
made on the scope, so later queries stay on the new server.

Resolution:

| Change | Module | Effect |
| --- | --- | --- |
| Four Cloudflare addresses with the TLS name `cloudflare-dns.com` after the Quad9 addresses | `network/dns.nix` | Quad9 stays the first choice; in France its `REFUSED` answers move resolved to Cloudflare, still over strict TLS |

The fix keeps working if Quad9 comes back: resolved starts on Quad9 at every boot.

## How to verify the fix

1. Restart resolved so that it starts again on the first Quad9 address, then resolve a name.

   ```bash
   sudo systemctl restart systemd-resolved
   ```

   ```bash
   resolvectl query cache.nixos.org
   ```

2. Check which server answered.

   ```bash
   resolvectl status | grep -A1 'Current DNS Server'
   ```

   In France, the `Global` section shows a Cloudflare address; in Ireland, a Quad9 address.

## Reference

| Source | Content |
| --- | --- |
| [TorrentFreak](https://torrentfreak.com/quad9-exits-france-as-expired-piracy-order-lingers-at-google-and-isps/) | Probes in France get `REFUSED` with extended error 18 |
| [resolved-dns-transaction.c, v262](https://github.com/systemd/systemd/blob/v262/src/resolve/resolved-dns-transaction.c) | `REFUSED` handling and `dns_transaction_limited_retry` |
| [resolved.conf(5)](https://www.freedesktop.org/software/systemd/man/latest/resolved.conf.html) | `DNS=`, `DNSOverTLS=`, `FallbackDNS=` |
