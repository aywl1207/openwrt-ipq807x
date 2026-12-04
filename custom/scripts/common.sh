#!/usr/bin/env bash
# Shared helpers for QNAP QHora-301W (OpenWrt 25.12 + NSS) fork tooling.
# shellcheck disable=SC2034
set -euo pipefail

CUSTOM_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CUSTOM_DIR="$(cd "${CUSTOM_SCRIPTS_DIR}/.." && pwd)"
ROOT="$(cd "${CUSTOM_DIR}/.." && pwd)"

CUSTOM_CONFIG_DIR="${CUSTOM_DIR}/config"
CUSTOM_FILES_DIR="${CUSTOM_DIR}/files"
CUSTOM_DOCS_DIR="${CUSTOM_DIR}/docs"

SEED_CONFIG="${CUSTOM_CONFIG_DIR}/qnap_301w.config"
REQUIRED_SYMBOLS="${CUSTOM_CONFIG_DIR}/required_symbols.txt"
FEEDS_APPEND="${CUSTOM_DIR}/feeds.conf.append"

# Stable marker for idempotent feeds append
FEEDS_MARKER_BEGIN="# BEGIN custom/feeds.conf.append"
FEEDS_MARKER_END="# END custom/feeds.conf.append"

log()  { printf '    %s\n' "$*"; }
info() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"
}

cd_root() {
  cd "${ROOT}"
}

# Materialize durable overlay → gitignored files/
materialize_overlay() {
  info "Materialize custom/files → files/"
  [[ -d "${CUSTOM_FILES_DIR}" ]] || die "missing overlay: ${CUSTOM_FILES_DIR}"
  mkdir -p "${ROOT}/files"
  rsync -a --delete "${CUSTOM_FILES_DIR}/" "${ROOT}/files/"
  find "${ROOT}/files/etc/init.d" "${ROOT}/files/etc/uci-defaults" -type f \
    -exec chmod +x {} \; 2>/dev/null || true
  find "${ROOT}/files/etc/hotplug.d" "${ROOT}/files/usr/sbin" -type f \
    -exec chmod +x {} \; 2>/dev/null || true
  find "${ROOT}/files/etc/config" "${ROOT}/files/etc/sysctl.d" -type f \
    -exec chmod 644 {} \; 2>/dev/null || true
  if [[ -f "${ROOT}/files/usr/lib/sqm/nss-zk.qos" ]]; then
    chmod 755 "${ROOT}/files/usr/lib/sqm/nss-zk.qos" || true
  fi
  log "overlay files: $(find "${ROOT}/files" -type f | wc -l)"
}

# Idempotent refresh of custom feeds block in feeds.conf.default.
append_feeds_conf() {
  local feeds="${ROOT}/feeds.conf.default"
  local tmp feed_abs
  [[ -f "${FEEDS_APPEND}" ]] || { log "no feeds append file — skip"; return 0; }
  [[ -f "${feeds}" ]] || die "missing ${feeds}"
  feed_abs="${ROOT}/custom/feed"
  [[ -d "${feed_abs}" ]] || die "missing local feed dir: ${feed_abs}"

  if grep -qF "${FEEDS_MARKER_BEGIN}" "${feeds}" 2>/dev/null; then
    info "Refresh custom feeds block in feeds.conf.default"
  else
    info "Append custom feeds block → feeds.conf.default"
  fi

  tmp="$(mktemp)"
  awk -v b="${FEEDS_MARKER_BEGIN}" -v e="${FEEDS_MARKER_END}" '
    $0 == b { skip = 1; next }
    skip && $0 == e { skip = 0; next }
    !skip { print }
  ' "${feeds}" > "${tmp}"

  sed -i -e :a -e '/^$/{$d;N;ba' -e '}' "${tmp}"

  {
    cat "${tmp}"
    printf '\n%s\n' "${FEEDS_MARKER_BEGIN}"
    sed -e '/./,$!d' -e '/^src-link[[:space:]]/d' "${FEEDS_APPEND}"
    printf 'src-link custom_feed %s\n' "${feed_abs}"
    printf '%s\n' "${FEEDS_MARKER_END}"
  } > "${feeds}"
  rm -f "${tmp}"
  log "feeds: custom_feed → ${feed_abs} (src-link)"
}

chmod_fork_scripts() {
  find "${CUSTOM_SCRIPTS_DIR}" -type f -name '*.sh' -exec chmod +x {} \;
}

require_seed_files() {
  [[ -f "${SEED_CONFIG}" ]] || die "missing ${SEED_CONFIG}"
}

# Copy single-device seed config into .config (does not run defconfig)
merge_config_stack() {
  require_seed_files
  info "Load single-device seed: custom/config/qnap_301w.config"
  cp -f "${SEED_CONFIG}" "${ROOT}/.config"
  # On ARM64 build hosts, OpenWrt's Go 1.4 bootstrap is unsupported; use host Go if present
  if [[ "$(uname -m)" == "aarch64" ]] && [[ -x "/usr/local/go/bin/go" ]]; then
    info "ARM64 host detected: using external Go bootstrap (/usr/local/go)"
    {
      echo '# CONFIG_GOLANG_BUILD_BOOTSTRAP is not set'
      echo 'CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT="/usr/local/go"'
    } >> "${ROOT}/.config"
  fi
}

# Re-assert critical rootfs packages =y after make defconfig
force_device_rootfs_packages() {
  local cfg="${ROOT}/.config"
  [[ -f "${cfg}" ]] || die "force_device_rootfs_packages: missing .config"
  info "Force critical rootfs packages =y (DEVICE_PACKAGES + feed apps)"
  {
    echo
    echo '# --- force_device_rootfs_packages (custom/scripts) ---'
    echo 'CONFIG_PACKAGE_ipq-wifi-qnap_301w=y'
    echo 'CONFIG_PACKAGE_wpad-openssl=y'
    echo 'CONFIG_PACKAGE_kmod-fs-f2fs=y'
    echo 'CONFIG_PACKAGE_f2fs-tools=y'
    echo 'CONFIG_PACKAGE_f2fsck=y'
    echo 'CONFIG_PACKAGE_mkf2fs=y'
    echo 'CONFIG_PACKAGE_luci-app-dns-rewrites=y'
    echo 'CONFIG_PACKAGE_luci-i18n-dns-rewrites-zh-tw=y'
    echo 'CONFIG_PACKAGE_luci-app-wol-api=y'
    echo 'CONFIG_PACKAGE_luci-i18n-wol-api-zh-tw=y'
    echo 'CONFIG_PACKAGE_etherwake=y'
    echo 'CONFIG_PACKAGE_sqm-scripts=y'
    echo 'CONFIG_PACKAGE_sqm-scripts-nss=y'
    echo 'CONFIG_PACKAGE_kmod-qca-nss-drv-qdisc=y'
    echo 'CONFIG_PACKAGE_kmod-qca-nss-drv-igs=y'
    echo 'CONFIG_PACKAGE_nss-firmware-ipq807x=y'
    echo 'CONFIG_PACKAGE_nss-firmware=y'
  } >> "${cfg}"
}

find_pkg_dir() {
  local name="$1"
  local candidate
  for candidate in \
    "${ROOT}/package/feeds/packages/${name}" \
    "${ROOT}/feeds/packages/net/${name}" \
    "${ROOT}/feeds/packages/utils/${name}"
  do
    if [[ -f "${candidate}/Makefile" ]]; then
      printf '%s' "${candidate}"
      return 0
    fi
  done
  return 1
}
