![OpenWrt logo](include/logo.png)

[![Build QNAP-301W 25.12 NSS](https://github.com/aywl1207/openwrt-ipq807x/actions/workflows/build-ipq807x.yml/badge.svg?branch=qnap-25.12-nss)](https://github.com/aywl1207/openwrt-ipq807x/actions/workflows/build-ipq807x.yml)

# openwrt-ipq807x (`qnap-25.12-nss`)

Streamlined single-device OpenWrt firmware for **QNAP QHora-301W** (`qualcommax/ipq807x`, 1 GB RAM), combining official **[OpenWrt `openwrt-25.12`](https://github.com/openwrt/openwrt/tree/openwrt-25.12)** (Linux 6.12 LTS, `apk`) with **[qosmio/openwrt-ipq](https://github.com/qosmio/openwrt-ipq)** Qualcomm **NSS 12.5** hardware offloading.

All fork-owned configurations, overlays, local packages, and build scripts live under [`custom/`](custom/).

## Included Components

| Category | Components |
|---|---|
| **Target** | QNAP QHora-301W only (`qualcommax/ipq807x`, 1024 MB memory profile, `apk`, 10G Aquantia PHY) |
| **Kernel & Wi-Fi** | Linux 6.12 LTS (`openwrt-25.12`) + `ath11k` NSS Wi-Fi offload, `wpad-openssl` (WPA3 SAE + 802.11k/v) |
| **NSS Offload** | `nss-drv`, `nss-dp`, `nss-ecm`, `nss-crypto`, `qdisc`, `igs`, `bridge-mgr`, `vlan-mgr` (NHSS **12.5**) |
| **SQM** | `nss-zk.qos` (`nsstbl` + `nssfq_codel`, 50 ms interval, deferred `S99sqm-nss-defer`, safe live reload) |
| **VPN & Tunnel** | `tailscale` (stripped `-s -w`, `GOGC=10`, `GOMEMLIMIT=128MiB`, LuCI zh-TW) + `cloudflared` (disabled by default) |
| **DNS** | `dnsmasq` + `https-dns-proxy` (DoH) + custom [`luci-app-dns-rewrites`](custom/feed/luci-app-dns-rewrites/) |
| **LAN & Discovery** | `avahi-nodbus-daemon` reflector (1024 legacy unicast slots), `udp-broadcast-relay-redux`, [`luci-app-wol-api`](custom/feed/luci-app-wol-api/) + `etherwake` |
| **Storage** | eMMC `f2fs` rootfs overlay + USB 3.0 storage (`usb3`, `usb-storage`, `uas`, `block-mount`, `ext4`, `exfat`, `vfat`) |
| **UI & Diagnostics** | LuCI (`luci-ssl-openssl`) + Argon theme + Traditional Chinese (`zh-TW`), `zram-swap` (256 MiB lzo-rle), `pstore`/`ramoops`, `mem-watch.sh`, 256 KB syslog buffer |

Unused bloat (`ttyd`, `miniupnpd`, `ddns`, `wifi_schedule`, `haveged`, legacy `iptables`/`ipset`, `telephony`/`video` feeds, and multi-device profiles) is excluded by default.

## NSS Rules to Keep in Mind

- **Disable conflicting offloads**: Keep `packet_steering=0`, `flow_offloading=0`, and `flow_offloading_hw=0` so NSS ECM handles acceleration cleanly (enforced on first boot by `99-nss-perf-pins`).
- **Avoid DSA bridge VLAN filtering**: Do not use `config bridge-vlan` on NSS Wi-Fi bridges; use separate bridges/VLAN sub-interfaces instead.
- **Do not tear down live NSS ingress qdisc/IFB**: `nss-zk.qos` and `sqm-nss-defer` intentionally keep IFB/ingress intact while WAN carrier is up to avoid `act_nssmirred` panics.

## Repository Layout

```text
custom/config/qnap_301w.config → make defconfig → force_device_rootfs_packages → verify-config.sh
```

| Path | Role |
|---|---|
| `feeds.conf.default` | Official `openwrt-25.12` (`packages`, `luci`, `routing`) + `qosmio/nss-packages` (`NSS-12.5-K6.x`) + `sqm-scripts-nss` + `qosmio/packages-extra` |
| `custom/config/qnap_301w.config` | Single-device QNAP QHora-301W Kconfig seed |
| `custom/config/required_symbols.txt` | Required `CONFIG_*=y` assertions checked in CI |
| `custom/feed/` | Local OpenWrt feed (`luci-app-dns-rewrites`, `luci-app-wol-api`, `udp-broadcast-relay-redux`) |
| `custom/files/` | Rootfs overlay (init scripts, `uci-defaults`, `nss-zk.qos`, Avahi config, sysctl, `mem-watch.sh`) |
| `custom/patches/avahi/` | Legacy unicast reflector slots patch (100 → 1024) |
| `custom/scripts/` | `prepare.sh`, `build.sh`, `apply-go-optimize.sh`, `verify-config.sh`, `verify-overlay.sh` |
| `.github/workflows/build-ipq807x.yml` | Self-hosted single-device build & GitHub Release workflow |

## Building

### GitHub Actions (Self-Hosted Runner)

Go to **Actions → Build QNAP-301W 25.12 NSS → Run workflow**, select branch **`qnap-25.12-nss`**, and run. Output images (`*qnap_301w*` and `sha256sums`) are published as a GitHub Release.

### Local / Container Build (x86_64 or ARM64 Linux)

```bash
# Optional: prepare feeds + verify config only
./custom/scripts/prepare.sh --config

# Full firmware build (adjust JOBS as needed)
JOBS=$(nproc) ./custom/scripts/build.sh
```

Output images are written to `bin/targets/qualcommax/ipq807x/`.

## Tracking OpenWrt 25.12 Updates

Because `openwrt-25.12` is a stable release branch on Linux 6.12 LTS, ongoing kernel point releases and security fixes can be merged directly:

```bash
git fetch openwrt openwrt-25.12
git merge openwrt/openwrt-25.12
```

If a kernel or `mac80211` bump shifts patch context in `target/linux/qualcommax/patches-6.12/` or `package/kernel/mac80211/patches/nss/`, refresh the affected patches and run a build to verify.

## Credits & License

- [OpenWrt](https://openwrt.org/) (`openwrt-25.12` stable branch)
- [qosmio/openwrt-ipq](https://github.com/qosmio/openwrt-ipq) & [qosmio/nss-packages](https://github.com/qosmio/nss-packages) (IPQ807x NSS 12.5 stack)
- [AgustinLorenzo/openwrt](https://github.com/AgustinLorenzo/openwrt) (earlier fork heritage)
- [JuliusBairaktaris/sqm-scripts-nss](https://github.com/JuliusBairaktaris/sqm-scripts-nss) (`nss-zk.qos` SQM base)

OpenWrt is licensed under **GPL-2.0**.
