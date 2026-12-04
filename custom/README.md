# QNAP QHora-301W — OpenWrt 25.12 + NSS 12.5 (`custom/`)

Streamlined single-device branch (`qnap-25.12-nss`) based on `qosmio/openwrt-ipq` (`25.12-nss`) merged with official `openwrt/openwrt` (`openwrt-25.12`, Linux 6.12 LTS).

## Quick commands

```bash
./custom/scripts/prepare.sh --feeds     # overlay + feeds + Go -s -w + avahi patch
./custom/scripts/prepare.sh --config    # + qnap_301w.config + defconfig + verify
./custom/scripts/build.sh               # full QNAP-301W firmware build
```

## Layout

| Path | Role |
|------|------|
| `config/qnap_301w.config` | Single-device QNAP QHora-301W seed config (NSS 12.5, 1GB profile, USB, Tailscale, Cloudflared, DoH, LuCI) |
| `config/required_symbols.txt` | Must-have `CONFIG_*=y` checks enforced in CI |
| `feed/` | Local OpenWrt feed (`luci-app-dns-rewrites`, `luci-app-wol-api`, `udp-broadcast-relay-redux`) |
| `files/` | Rootfs overlay (init, uci-defaults, `nss-zk.qos`, Avahi reflector, sysctl, `mem-watch.sh`) |
| `patches/avahi/` | Legacy unicast reflector slots patch (100 → 1024) |
| `scripts/` | `common.sh`, `prepare.sh`, `build.sh`, `apply-go-optimize.sh`, `verify-config.sh`, `verify-overlay.sh` |

## Updating from OpenWrt 25.12

Official `openwrt-25.12` stays on Linux 6.12 LTS with security and point-release updates:

```bash
git fetch openwrt openwrt-25.12
git merge openwrt/openwrt-25.12
```

Then run `.github/workflows/build-ipq807x.yml` (`Build QNAP-301W 25.12 NSS`).
