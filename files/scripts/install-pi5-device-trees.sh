#!/usr/bin/env bash
set -euo pipefail

test "$(uname -m)" = aarch64
shopt -s nullglob
kernels=(/usr/lib/modules/*/vmlinuz)
if (( ${#kernels[@]} != 1 )); then
    printf 'Expected exactly one bootable ARM64 kernel in the Joey image.\n' >&2
    exit 1
fi

module_dir=${kernels[0]%/*}
kernel=${module_dir##*/}
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
# Joey reports raspberrypi,5-model-b and brcm,bcm2712.
board=bcm2712-rpi-5-b.dtb
package="kernel-core-$kernel"
dnf download --destdir "$scratch" "$package"
rpm="$scratch/$package.rpm"
test "$(rpm -qp --qf '%{VERSION}-%{RELEASE}.%{ARCH}' "$rpm")" = "$kernel"
verification=$(rpmkeys --verbose --checksig "$rpm")
printf '%s\n' "$verification"
grep -Eiq 'signature, .*: OK$' <<<"$verification"

(
    cd "$scratch"
    rpm2cpio "$rpm" | cpio -idm --quiet "./lib/modules/$kernel/dtb/broadcom/$board"
)

source="$scratch/lib/modules/$kernel/dtb/broadcom/$board"
test "$(od -An -tx1 -N4 "$source" | tr -d '[:space:]')" = d00dfeed

# OSTree emits a GRUB-compatible devicetree entry for this exact filename.
install -m 0644 "$source" "$module_dir/devicetree"
