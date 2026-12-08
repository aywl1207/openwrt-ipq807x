![OpenWrt logo](include/logo.png)

[![Build QNAP-301W 25.12 NSS](https://github.com/aywl1207/openwrt-ipq807x-qnap-301w/actions/workflows/build-ipq807x.yml/badge.svg?branch=openwrt-25.12-nss)](https://github.com/aywl1207/openwrt-ipq807x-qnap-301w/actions/workflows/build-ipq807x.yml)

# openwrt-ipq807x-qnap-301w (`openwrt-25.12-nss`)

Streamlined single-device OpenWrt firmware for **QNAP QHora-301W** (`qualcommax/ipq807x`, 1 GB RAM), combining official **[OpenWrt `openwrt-25.12`](https://github.com/openwrt/openwrt/tree/openwrt-25.12)** (Linux 6.12 LTS, `apk`) with **[qosmio/openwrt-ipq](https://github.com/qosmio/openwrt-ipq)** Qualcomm **NSS 12.5** hardware offloading and the companion **[aywl1207/nss-packages](https://github.com/aywl1207/nss-packages)** feed (`NSS-12.5-K6.x`).

All fork-owned configurations, overlays, local packages, and build scripts live under [`custom/`](custom/). The legacy `custom_main_nss` branch is preserved as an archive.

## Included Components

| Category | Components |
|---|---|
| **Target** | QNAP QHora-301W only (`qualcommax/ipq807x`, 512M ath11k / 1 GB RAM profile, `apk`, dual 10G Aquantia AQR113C PHY) |
| **Kernel & Wi-Fi** | Linux 6.12 LTS (`openwrt-25.12`) + `ath11k` NSS Wi-Fi offload (`WLAN.HK.2.9.0.1-02146` + `999-904-Revert-233` 2K RX buffer alignment), `wpad-openssl` (WPA3 SAE + 802.11k/v) |
| **NSS Offload** | `nss-drv`, `nss-dp`, `nss-ecm`, `nss-crypto`, `qdisc`, `igs`, `bridge-mgr`, `vlan-mgr` (NHSS **12.5**, via [`aywl1207/nss-packages`](https://github.com/aywl1207/nss-packages)) |
| **SQM** | `nss-zk.qos` (`nsstbl` + `nssfq_codel`, 50 ms interval, deferred `S99sqm-nss-defer`, safe live reload) |
| **VPN & Tunnel** | `tailscale` (stripped `-s -w`, `GOGC=10`, `GOMEMLIMIT=128MiB`, LuCI zh-TW) + `cloudflared` (disabled by default) |
| **DNS** | `dnsmasq` + `https-dns-proxy` (DoH) + custom [`luci-app-dns-rewrites`](custom/feed/luci-app-dns-rewrites/) |
| **LAN & Discovery** | `avahi-nodbus-daemon` reflector (1024 legacy unicast slots), `udp-broadcast-relay-redux`, [`luci-app-wol-api`](custom/feed/luci-app-wol-api/) + `etherwake` |
| **Storage** | eMMC `f2fs` rootfs overlay + USB 3.0 storage (`usb3`, `usb-storage`, `uas`, `block-mount` with internal flash filter in `10-mount`, `ext4`, `exfat`, `vfat`) |
| **UI & Diagnostics** | LuCI (`luci-ssl-openssl`) + Argon theme + Traditional Chinese (`zh-TW`), `zram-swap` (256 MiB lzo-rle), `pstore`/`ramoops`, `mem-watch.sh`, `devmem`, 256 KB syslog buffer |

Unused bloat (`ttyd`, `miniupnpd`, `ddns`, `wifi_schedule`, `haveged`, legacy `iptables`/`ipset`, `telephony`/`video` feeds, and multi-device profiles) is excluded by default.

## Key QNAP QHora-301W Fixes

- **NSS Boot Coldplug Stall Fix**: `package/system/fstools/files/mount.hotplug` skips internal flash/block devices (`mtdblock*`, `mmcblk0*`, `ubi*`, `loop*`, `zram*`, `fit*`) while preserving external USB auto-mount, and [`aywl1207/nss-packages`](https://github.com/aywl1207/nss-packages) pre-creates `qca-nss0.bin` / `qca-nss1.bin` retail symlinks at package install time — eliminating the ~20s `procd` stall inside `nss_hal_probe()` and keeping wired EDMA RX healthy on all ports (`10g-1`, `10g-2`, `lan1`–`lan4`).
- **ath11k 512M NSS Profile Alignment**: Uses `WLAN.HK.2.9.0.1-02146` firmware with `999-904-Revert-233` so `ath11k_nss_init` keeps 2048-byte `DP_RX_BUFFER_SIZE` with `CONFIG_ATH11K_MEM_PROFILE_512M=y`.

## NSS Rules to Keep in Mind

- **Disable conflicting offloads**: Keep `packet_steering=0`, `flow_offloading=0`, and `flow_offloading_hw=0` so NSS ECM handles acceleration cleanly (enforced on first boot by `99-nss-perf-pins`).
- **Avoid DSA bridge VLAN filtering**: Do not use `config bridge-vlan` on NSS Wi-Fi bridges; use separate bridges/VLAN sub-interfaces instead.
- **Do not tear down live NSS ingress qdisc/IFB**: `nss-zk.qos` and `sqm-nss-defer` intentionally keep IFB/ingress intact while WAN carrier is up to avoid `act_nssmirred` panics.

## Repository Layout & Companion Feed

```text
custom/config/qnap_301w.config → make defconfig → force_device_rootfs_packages → verify-config.sh
```

| Path / Repo | Role |
|---|---|
| [`aywl1207/nss-packages`](https://github.com/aywl1207/nss-packages) (`NSS-12.5-K6.x`) | Companion NSS 12.5 feed (`nss-firmware` pre-created symlinks, `qca-nss-drv` NAPI IRQ & FW rebuild fixes, `qca-nss-ecm` directional UDP QoS fix, `qca-ssdk-shell` parallel build fix) |
| `feeds.conf.default` | Official `openwrt-25.12` (`packages`, `luci`, `routing`) + `aywl1207/nss-packages` (`NSS-12.5-K6.x`) + `sqm-scripts-nss` + `qosmio/packages-extra` |
| `custom/config/qnap_301w.config` | Single-device QNAP QHora-301W Kconfig seed |
| `custom/config/required_symbols.txt` | Required `CONFIG_*=y` assertions checked in CI |
| `custom/feed/` | Local OpenWrt feed (`luci-app-dns-rewrites`, `luci-app-wol-api`, `udp-broadcast-relay-redux`) |
| `custom/files/` | Rootfs overlay (init scripts, `uci-defaults`, `nss-zk.qos`, Avahi config, sysctl, `mem-watch.sh`) |
| `custom/patches/avahi/` | Legacy unicast reflector slots patch (100 → 1024) |
| `custom/scripts/` | `prepare.sh`, `build.sh`, `apply-go-optimize.sh`, `verify-config.sh`, `verify-overlay.sh` |
| `.github/workflows/build-ipq807x.yml` | GitHub-hosted (`ubuntu-24.04`) single-device build & GitHub Release workflow |

## Building

### GitHub Actions (GitHub-Hosted Runner)

Go to **Actions → Build QNAP-301W 25.12 NSS → Run workflow**, select branch **`openwrt-25.12-nss`**, choose whether to mark as `make_latest` / `prerelease`, and run. The workflow builds on `ubuntu-24.04` with `dl/` caching, uploads 7-day workflow artifacts, and publishes a GitHub Release (`*qnap_301w*` and `sha256sums`).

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
