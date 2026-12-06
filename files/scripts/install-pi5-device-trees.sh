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
boards=(bcm2712-rpi-5-b.dtb bcm2712-d-rpi-5-b.dtb)
package="kernel-core-$kernel"
dnf download --destdir "$scratch" "$package"
rpm="$scratch/$package.rpm"
test "$(rpm -qp --qf '%{VERSION}-%{RELEASE}.%{ARCH}' "$rpm")" = "$kernel"
verification=$(rpmkeys --verbose --checksig "$rpm")
printf '%s\n' "$verification"
grep -Eiq 'signature, .*: OK$' <<<"$verification"

(
    cd "$scratch"
    rpm2cpio "$rpm" | cpio -idm --quiet \
        "./lib/modules/$kernel/dtb/broadcom/${boards[0]}" \
        "./lib/modules/$kernel/dtb/broadcom/${boards[1]}"
)

for board in "${boards[@]}"; do
    source="$scratch/lib/modules/$kernel/dtb/broadcom/$board"
    test "$(od -An -tx1 -N4 "$source" | tr -d '[:space:]')" = d00dfeed
    install -Dm0644 "$source" "$module_dir/dtb/broadcom/$board"
done
