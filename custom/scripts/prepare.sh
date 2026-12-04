#!/usr/bin/env bash
# One-shot fork prepare: overlay, feeds append, optional feeds+go optimize+config.
#
# Usage:
#   ./custom/scripts/prepare.sh              # overlay + feeds append only
#   ./custom/scripts/prepare.sh --feeds      # + feeds update/install + go strip
#   ./custom/scripts/prepare.sh --config     # + qnap_301w.config + make defconfig + verify
#
set -euo pipefail
# shellcheck source=common.sh
source "$(cd "$(dirname "$0")" && pwd)/common.sh"
cd_root

DO_FEEDS=0
DO_CONFIG=0
for arg in "$@"; do
  case "${arg}" in
    --feeds)  DO_FEEDS=1 ;;
    --config) DO_CONFIG=1; DO_FEEDS=1 ;;
    --help|-h)
      sed -n '2,10p' "$0"
      exit 0
      ;;
    *) die "unknown arg: ${arg}" ;;
  esac
done

need_cmd rsync
chmod_fork_scripts
materialize_overlay
append_feeds_conf

# apply-go-optimize.sh and the avahi feed patch edit the packages clone.
# Reset uncommitted edits inside feed clones before `feeds update`.
reset_dirty_feed_clones() {
  local dir top feed
  local -a dirs=()
  shopt -s nullglob
  dirs=("${ROOT}/feeds"/*)
  shopt -u nullglob
  for dir in "${dirs[@]}"; do
    [[ -d "${dir}/.git" ]] || continue
    top="$(git -C "${dir}" rev-parse --show-toplevel 2>/dev/null)" || continue
    [[ "$(readlink -f "${top}")" == "$(readlink -f "${dir}")" ]] || continue
    [[ -n "$(git -C "${dir}" status --porcelain)" ]] || continue
    feed="$(basename "${dir}")"
    info "Reset uncommitted edits in feeds/${feed} before update"
    git -C "${dir}" reset --hard HEAD
    git -C "${dir}" clean -fd
  done
}

if [[ "${DO_FEEDS}" -eq 1 ]]; then
  need_cmd make
  info "feeds update / install"
  grep -qE '^src-link[[:space:]]+custom_feed[[:space:]]' feeds.conf.default \
    || die "feeds.conf.default missing src-link custom_feed after append_feeds_conf"
  reset_dirty_feed_clones
  ./scripts/feeds update -a
  ./scripts/feeds update custom_feed
  ./scripts/feeds install -a
  ./scripts/feeds install tailscale luci-app-tailscale-community cloudflared https-dns-proxy 2>/dev/null || true

  for pkg in luci-app-dns-rewrites luci-app-wol-api udp-broadcast-relay-redux; do
    info "Install ${pkg} from custom_feed"
    if ! ./scripts/feeds install -p custom_feed "${pkg}"; then
      ./scripts/feeds install "${pkg}" \
        || die "feeds install ${pkg} failed (is custom_feed linked?)"
    fi
    if [[ ! -f "package/feeds/custom_feed/${pkg}/Makefile" ]] \
       && [[ ! -f "feeds/custom_feed/${pkg}/Makefile" ]]; then
      die "${pkg} not present after feeds install"
    fi
    log "OK ${pkg} feed package installed"
  done

  ls -la package/feeds/custom_feed/ 2>/dev/null || ls -la feeds/custom_feed/ | head
  "${CUSTOM_SCRIPTS_DIR}/apply-go-optimize.sh"

  avahi_slot_patch="${CUSTOM_DIR}/patches/avahi/030-legacy-unicast-slots.patch"
  avahi_slot_dst="${ROOT}/feeds/packages/libs/avahi/patches/030-legacy-unicast-slots.patch"
  if [[ -f "${avahi_slot_patch}" && -d "$(dirname "${avahi_slot_dst}")" ]]; then
    cp -f "${avahi_slot_patch}" "${avahi_slot_dst}"
    log "OK avahi legacy-unicast slots patch (1024)"
  else
    die "avahi slots patch missing or avahi package not installed"
  fi
else
  "${CUSTOM_SCRIPTS_DIR}/verify-overlay.sh"
fi

if [[ "${DO_CONFIG}" -eq 1 ]]; then
  merge_config_stack
  info "make defconfig"
  make defconfig
  force_device_rootfs_packages
  info "make defconfig (after force_device_rootfs_packages)"
  make defconfig
  "${CUSTOM_SCRIPTS_DIR}/verify-config.sh"
  "${CUSTOM_SCRIPTS_DIR}/verify-overlay.sh"
fi

info "prepare complete"
