#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/envsetup.sh"

init_repo() {
    local path="$1"
    local label="$2"

    if [[ ! -d "${path}" ]]; then
        printf '[SKIP] %s: missing directory %s\n' "${label}" "${path}"
        return 0
    fi

    if [[ -d "${path}/.git" ]]; then
        printf '[KEEP] %s: already a git repository %s\n' "${label}" "${path}"
        return 0
    fi

    git init -b main "${path}" >/dev/null
    printf '[INIT] %s: %s\n' "${label}" "${path}"
}

init_repo "${SDK_TOP}/manifest" "manifest"
init_repo "${TOOLS_DIR}" "tools"
init_repo "${UBOOT_DIR}" "u-boot"
init_repo "${LINUX_DIR}" "linux"
init_repo "${BUILDROOT_DIR}" "buildroot"

printf '\n'
printf 'Git identity status:\n'
if git config --global --get user.name >/dev/null 2>&1; then
    printf '  user.name  = %s\n' "$(git config --global --get user.name)"
else
    printf '  user.name  = <not set>\n'
fi

if git config --global --get user.email >/dev/null 2>&1; then
    printf '  user.email = %s\n' "$(git config --global --get user.email)"
else
    printf '  user.email = <not set>\n'
fi

printf '\n'
printf 'Next step after setting git identity:\n'
printf '  git -C %s add . && git -C %s commit -m "Initial manifest"\n' "${SDK_TOP}/manifest" "${SDK_TOP}/manifest"
printf '  git -C %s add . && git -C %s commit -m "Initial tools"\n' "${TOOLS_DIR}" "${TOOLS_DIR}"
printf '  git -C %s add . && git -C %s commit -m "Import U-Boot"\n' "${UBOOT_DIR}" "${UBOOT_DIR}"
printf '  git -C %s add . && git -C %s commit -m "Import Linux"\n' "${LINUX_DIR}" "${LINUX_DIR}"
printf '  git -C %s add . && git -C %s commit -m "Import Buildroot"\n' "${BUILDROOT_DIR}" "${BUILDROOT_DIR}"

