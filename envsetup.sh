#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "This file must be sourced: source tools/envsetup.sh" >&2
    exit 1
fi

_sdk_env_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SDK_TOP="$(cd "${_sdk_env_dir}/.." && pwd)"
export TOOLS_DIR="${_sdk_env_dir}"
export SDK_OUTPUT_DIR="${SDK_OUTPUT_DIR:-${SDK_TOP}/output}"
export SDK_LAYOUT="${SDK_LAYOUT:-current}"

sdk_use_current_layout() {
    export ATF_DIR="${ATF_DIR:-${SDK_TOP}/boot/arm-trusted-firmware}"
    export UBOOT_DIR="${UBOOT_DIR:-${SDK_TOP}/boot/u-boot-2026.01}"
    export LINUX_DIR="${LINUX_DIR:-${SDK_TOP}/linux-6.18}"
    export BUILDROOT_DIR="${BUILDROOT_DIR:-${SDK_TOP}/buildroot-2025.02}"
}

sdk_use_repo_layout() {
    export ATF_DIR="${ATF_DIR:-${SDK_TOP}/boot/arm-trusted-firmware}"
    export UBOOT_DIR="${UBOOT_DIR:-${SDK_TOP}/boot/u-boot-2026.01}"
    export LINUX_DIR="${LINUX_DIR:-${SDK_TOP}/linux-6.18}"
    export BUILDROOT_DIR="${BUILDROOT_DIR:-${SDK_TOP}/buildroot-2025.02}"
}

sdk_show_paths() {
    cat <<EOF
SDK_TOP=${SDK_TOP}
SDK_LAYOUT=${SDK_LAYOUT}
ATF_DIR=${ATF_DIR}
UBOOT_DIR=${UBOOT_DIR}
LINUX_DIR=${LINUX_DIR}
BUILDROOT_DIR=${BUILDROOT_DIR}
TOOLS_DIR=${TOOLS_DIR}
SDK_OUTPUT_DIR=${SDK_OUTPUT_DIR}
EOF
}

case "${SDK_LAYOUT}" in
    current)
        sdk_use_current_layout
        ;;
    repo)
        sdk_use_repo_layout
        ;;
    *)
        echo "Unsupported SDK_LAYOUT: ${SDK_LAYOUT}" >&2
        return 1
        ;;
esac

unset _sdk_env_dir
