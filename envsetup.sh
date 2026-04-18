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
export ARCH="arm64"

# ── Host development dependencies ─────────────────────────────────────
# Packages required for building ARM v8 (aarch64) Linux kernel, U-Boot,
# ARM Trusted Firmware, and Buildroot from source.
_HOST_DEPS=(
    # essential build tools
    build-essential bc bison flex libssl-dev
    # kernel / device-tree
    libncurses-dev kmod cpio
    # U-Boot / ATF
    python3 python3-dev python3-setuptools python3-pyelftools
    swig libgnutls28-dev
    # Buildroot
    rsync unzip file wget curl
    # general utilities
    git device-tree-compiler dosfstools mtools
    # libelf (needed by objtool / BPF in newer kernels)
    libelf-dev
)

sdk_install_host_deps() {
    echo "[host-deps] Checking host development packages..."
    local missing=()
    for pkg in "${_HOST_DEPS[@]}"; do
        if ! dpkg -s "${pkg}" &>/dev/null; then
            missing+=("${pkg}")
        fi
    done

    if [[ ${#missing[@]} -eq 0 ]]; then
        echo "[host-deps] All required packages are already installed."
        return 0
    fi

    echo "[host-deps] Missing packages: ${missing[*]}"
    echo "[host-deps] Installing with apt (sudo required)..."
    sudo apt-get update -qq && sudo apt-get install -y -qq "${missing[@]}" || {
        echo "[host-deps] ERROR: package installation failed." >&2
        echo "[host-deps] Please run manually:" >&2
        echo "  sudo apt-get install ${missing[*]}" >&2
        return 1
    }
    echo "[host-deps] Host dependencies installed successfully."
}

sdk_install_host_deps
# ── end host dependencies ──────────────────────────────────────────────

# ── GCC 13.2 aarch64 cross-compiler toolchain ──────────────────────────
# Official download page:
# https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads
#
# This SDK uses Arm GNU Toolchain 13.2.Rel1 for the official
# `aarch64-none-linux-gnu` target. To be compatible with common ATF/U-Boot
# examples, envsetup also exposes `aarch64-linux-gnu-*` wrapper names.
_GCC_VER="${SDK_GCC_VER:-13.2.rel1}"
_GCC_OFFICIAL_TRIPLE="aarch64-none-linux-gnu"
_GCC_COMPAT_TRIPLE="aarch64-linux-gnu"
_GCC_TOOLCHAIN_NAME="arm-gnu-toolchain-${_GCC_VER}-x86_64-${_GCC_OFFICIAL_TRIPLE}"
_GCC_TARBALL="${_GCC_TOOLCHAIN_NAME}.tar.xz"
_GCC_URL="https://developer.arm.com/-/media/files/downloads/gnu/${_GCC_VER}/binrel/${_GCC_TARBALL}"
# The archive extracts with "Rel1" (capital R) instead of "rel1".
_GCC_EXTRACT_DIR="arm-gnu-toolchain-13.2.Rel1-x86_64-${_GCC_OFFICIAL_TRIPLE}"
_GCC_INSTALL_DIR="${TOOLS_DIR}/${_GCC_EXTRACT_DIR}"
_GCC_COMPAT_BIN_DIR="${TOOLS_DIR}/toolchain-compat/bin"

sdk_prepend_path() {
    local dir="$1"
    case ":${PATH}:" in
        *":${dir}:"*) ;;
        *) export PATH="${dir}:${PATH}" ;;
    esac
}

sdk_download_file() {
    local url="$1"
    local output="$2"

    if command -v wget &>/dev/null; then
        wget -q --show-progress -O "${output}" "${url}" || {
            echo "[toolchain] ERROR: wget download failed: ${url}" >&2
            return 1
        }
    elif command -v curl &>/dev/null; then
        curl -L --progress-bar -o "${output}" "${url}" || {
            echo "[toolchain] ERROR: curl download failed: ${url}" >&2
            return 1
        }
    else
        echo "[toolchain] ERROR: neither wget nor curl is available." >&2
        return 1
    fi
}

sdk_setup_toolchain_compat() {
    local tool
    local tool_name
    local compat_name

    mkdir -p "${_GCC_COMPAT_BIN_DIR}" || {
        echo "[toolchain] ERROR: cannot create ${_GCC_COMPAT_BIN_DIR}" >&2
        return 1
    }

    for tool in "${_GCC_INSTALL_DIR}/bin/${_GCC_OFFICIAL_TRIPLE}-"*; do
        [[ -f "${tool}" ]] || continue
        tool_name="$(basename "${tool}")"
        compat_name="${tool_name/#${_GCC_OFFICIAL_TRIPLE}-/${_GCC_COMPAT_TRIPLE}-}"
        ln -snf "${tool}" "${_GCC_COMPAT_BIN_DIR}/${compat_name}" || {
            echo "[toolchain] ERROR: failed to create compatibility link ${compat_name}" >&2
            return 1
        }
    done

    sdk_prepend_path "${_GCC_COMPAT_BIN_DIR}"
}

sdk_setup_toolchain() {
    if [[ -x "${_GCC_INSTALL_DIR}/bin/${_GCC_OFFICIAL_TRIPLE}-gcc" ]]; then
        echo "[toolchain] GCC ${_GCC_VER} aarch64 toolchain found."
    else
        echo "[toolchain] GCC ${_GCC_VER} aarch64 toolchain not found, setting up..."
        echo "[toolchain] Download URL: ${_GCC_URL}"

        if [[ ! -f "${TOOLS_DIR}/${_GCC_TARBALL}" ]]; then
            echo "[toolchain] Downloading ${_GCC_TARBALL} ..."
            sdk_download_file "${_GCC_URL}" "${TOOLS_DIR}/${_GCC_TARBALL}" || return 1
        fi

        echo "[toolchain] Extracting ${_GCC_TARBALL} ..."
        tar -xf "${TOOLS_DIR}/${_GCC_TARBALL}" -C "${TOOLS_DIR}" || {
            echo "[toolchain] ERROR: extraction failed." >&2
            return 1
        }

        if [[ ! -x "${_GCC_INSTALL_DIR}/bin/${_GCC_OFFICIAL_TRIPLE}-gcc" ]]; then
            echo "[toolchain] ERROR: gcc binary not found after extraction." >&2
            return 1
        fi
        echo "[toolchain] GCC ${_GCC_VER} aarch64 toolchain ready."
    fi

    export GCC_TOOLCHAIN_DIR="${_GCC_INSTALL_DIR}"
    export GCC_TOOLCHAIN_URL="${_GCC_URL}"
    export CROSS_COMPILE="${CROSS_COMPILE:-${_GCC_OFFICIAL_TRIPLE}-}"
    export CROSS_COMPILE_COMPAT="${_GCC_COMPAT_TRIPLE}-"

    sdk_prepend_path "${_GCC_INSTALL_DIR}/bin"
    sdk_setup_toolchain_compat || return 1
}

sdk_setup_toolchain
# ── end toolchain setup ─────────────────────────────────────────────────

# ── GCC 13.2 arm-none-eabi toolchain for RK3399 M0 firmware ────────────
# RK3399 ATF builds a separate Cortex-M0 firmware blob and expects the
# `arm-none-eabi-*` toolchain family. Keep this toolchain local to the SDK,
# just like the AArch64 toolchain above, so users do not need a host-global
# installation.
_M0_GCC_VER="${SDK_M0_GCC_VER:-13.2.rel1}"
_M0_GCC_OFFICIAL_TRIPLE="arm-none-eabi"
_M0_GCC_TOOLCHAIN_NAME="arm-gnu-toolchain-${_M0_GCC_VER}-x86_64-${_M0_GCC_OFFICIAL_TRIPLE}"
_M0_GCC_TARBALL="${_M0_GCC_TOOLCHAIN_NAME}.tar.xz"
_M0_GCC_URL="https://developer.arm.com/-/media/files/downloads/gnu/${_M0_GCC_VER}/binrel/${_M0_GCC_TARBALL}"
# The archive extracts with "Rel1" (capital R) instead of "rel1".
_M0_GCC_EXTRACT_DIR="arm-gnu-toolchain-13.2.Rel1-x86_64-${_M0_GCC_OFFICIAL_TRIPLE}"
_M0_GCC_INSTALL_DIR="${TOOLS_DIR}/${_M0_GCC_EXTRACT_DIR}"

sdk_setup_m0_toolchain() {
    if [[ -x "${_M0_GCC_INSTALL_DIR}/bin/${_M0_GCC_OFFICIAL_TRIPLE}-gcc" ]]; then
        echo "[toolchain] GCC ${_M0_GCC_VER} arm-none-eabi toolchain found."
    else
        echo "[toolchain] GCC ${_M0_GCC_VER} arm-none-eabi toolchain not found, setting up..."
        echo "[toolchain] Download URL: ${_M0_GCC_URL}"

        if [[ ! -f "${TOOLS_DIR}/${_M0_GCC_TARBALL}" ]]; then
            echo "[toolchain] Downloading ${_M0_GCC_TARBALL} ..."
            sdk_download_file "${_M0_GCC_URL}" "${TOOLS_DIR}/${_M0_GCC_TARBALL}" || return 1
        fi

        echo "[toolchain] Extracting ${_M0_GCC_TARBALL} ..."
        tar -xf "${TOOLS_DIR}/${_M0_GCC_TARBALL}" -C "${TOOLS_DIR}" || {
            echo "[toolchain] ERROR: extraction failed." >&2
            return 1
        }

        if [[ ! -x "${_M0_GCC_INSTALL_DIR}/bin/${_M0_GCC_OFFICIAL_TRIPLE}-gcc" ]]; then
            echo "[toolchain] ERROR: M0 gcc binary not found after extraction." >&2
            return 1
        fi
        echo "[toolchain] GCC ${_M0_GCC_VER} arm-none-eabi toolchain ready."
    fi

    export M0_GCC_TOOLCHAIN_DIR="${_M0_GCC_INSTALL_DIR}"
    export M0_GCC_TOOLCHAIN_URL="${_M0_GCC_URL}"
    export M0_CROSS_COMPILE="${M0_CROSS_COMPILE:-${_M0_GCC_OFFICIAL_TRIPLE}-}"

    sdk_prepend_path "${_M0_GCC_INSTALL_DIR}/bin"
}

sdk_setup_m0_toolchain
# ── end M0 toolchain setup ──────────────────────────────────────────────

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
ARCH=${ARCH}
ATF_DIR=${ATF_DIR}
UBOOT_DIR=${UBOOT_DIR}
LINUX_DIR=${LINUX_DIR}
BUILDROOT_DIR=${BUILDROOT_DIR}
TOOLS_DIR=${TOOLS_DIR}
SDK_OUTPUT_DIR=${SDK_OUTPUT_DIR}
CROSS_COMPILE=${CROSS_COMPILE}
CROSS_COMPILE_COMPAT=${CROSS_COMPILE_COMPAT}
GCC_TOOLCHAIN_DIR=${GCC_TOOLCHAIN_DIR}
GCC_TOOLCHAIN_URL=${GCC_TOOLCHAIN_URL}
M0_CROSS_COMPILE=${M0_CROSS_COMPILE}
M0_GCC_TOOLCHAIN_DIR=${M0_GCC_TOOLCHAIN_DIR}
M0_GCC_TOOLCHAIN_URL=${M0_GCC_TOOLCHAIN_URL}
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
