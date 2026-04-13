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
_GCC_VER="13.2.rel1"
_GCC_TOOLCHAIN_NAME="arm-gnu-toolchain-${_GCC_VER}-x86_64-aarch64-none-linux-gnu"
_GCC_TARBALL="${_GCC_TOOLCHAIN_NAME}.tar.xz"
_GCC_URL="https://developer.arm.com/-/media/files/downloads/gnu/${_GCC_VER}/binrel/${_GCC_TARBALL}"
# The archive extracts with "Rel1" (capital R) instead of "rel1"
_GCC_EXTRACT_DIR="arm-gnu-toolchain-13.2.Rel1-x86_64-aarch64-none-linux-gnu"
_GCC_INSTALL_DIR="${TOOLS_DIR}/${_GCC_EXTRACT_DIR}"

sdk_setup_toolchain() {
    # Already extracted – just configure
    if [[ -x "${_GCC_INSTALL_DIR}/bin/aarch64-none-linux-gnu-gcc" ]]; then
        echo "[toolchain] GCC ${_GCC_VER} aarch64 toolchain found."
    else
        echo "[toolchain] GCC ${_GCC_VER} aarch64 toolchain not found, setting up..."

        # Download if tarball is missing
        if [[ ! -f "${TOOLS_DIR}/${_GCC_TARBALL}" ]]; then
            echo "[toolchain] Downloading ${_GCC_TARBALL} ..."
            if command -v wget &>/dev/null; then
                wget -q --show-progress -O "${TOOLS_DIR}/${_GCC_TARBALL}" "${_GCC_URL}" || {
                    echo "[toolchain] ERROR: wget download failed." >&2
                    return 1
                }
            elif command -v curl &>/dev/null; then
                curl -L --progress-bar -o "${TOOLS_DIR}/${_GCC_TARBALL}" "${_GCC_URL}" || {
                    echo "[toolchain] ERROR: curl download failed." >&2
                    return 1
                }
            else
                echo "[toolchain] ERROR: neither wget nor curl is available." >&2
                return 1
            fi
        fi

        # Extract
        echo "[toolchain] Extracting ${_GCC_TARBALL} ..."
        tar -xf "${TOOLS_DIR}/${_GCC_TARBALL}" -C "${TOOLS_DIR}" || {
            echo "[toolchain] ERROR: extraction failed." >&2
            return 1
        }

        if [[ ! -x "${_GCC_INSTALL_DIR}/bin/aarch64-none-linux-gnu-gcc" ]]; then
            echo "[toolchain] ERROR: gcc binary not found after extraction." >&2
            return 1
        fi
        echo "[toolchain] GCC ${_GCC_VER} aarch64 toolchain ready."
    fi

    export CROSS_COMPILE="aarch64-none-linux-gnu-"
    export GCC_TOOLCHAIN_DIR="${_GCC_INSTALL_DIR}"

    # Add toolchain bin to PATH (avoid duplicates)
    case ":${PATH}:" in
        *":${_GCC_INSTALL_DIR}/bin:"*) ;;
        *) export PATH="${_GCC_INSTALL_DIR}/bin:${PATH}" ;;
    esac
}

sdk_setup_toolchain
# ── end toolchain setup ─────────────────────────────────────────────────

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
GCC_TOOLCHAIN_DIR=${GCC_TOOLCHAIN_DIR}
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
