#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/envsetup.sh"

usage() {
    cat <<EOF
Usage: $(basename "$0") <target>

Targets:
  info   Show resolved workspace paths
  check  Verify that the expected component directories exist
EOF
}

check_dir() {
    local path="$1"
    local name="$2"

    if [[ -d "${path}" ]]; then
        printf '[OK] %s: %s\n' "${name}" "${path}"
    else
        printf '[MISS] %s: %s\n' "${name}" "${path}"
        return 1
    fi
}

target="${1:-}"

case "${target}" in
    info)
        sdk_show_paths
        ;;
    check)
        check_dir "${ATF_DIR}" "ATF"
        check_dir "${UBOOT_DIR}" "U-Boot"
        check_dir "${LINUX_DIR}" "Linux"
        check_dir "${BUILDROOT_DIR}" "Buildroot"
        ;;
    *)
        usage
        exit 1
        ;;
esac

