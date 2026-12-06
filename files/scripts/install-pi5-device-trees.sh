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
rpm="$scratch/$package.rpm"

# The active Fedora repositories can retire a kernel before uCore moves on.
version=$(rpm -q --qf '%{VERSION}' "$package")
release=$(rpm -q --qf '%{RELEASE}' "$package")
[[ $release =~ ^[[:alnum:]._-]+[.]fc([0-9]+)$ ]]
fedora_release=${BASH_REMATCH[1]}
fingerprint=$(rpmkeys --list | awk -v identity="<fedora-$fedora_release-primary@fedoraproject.org>" '$0 ~ identity {print $1}')
[[ $fingerprint =~ ^[a-fA-F0-9]{40}$ ]]
if ! dnf download --destdir "$scratch" "$package"; then
    key_id=${fingerprint: -8}
    curl --fail --location --retry 2 --max-time 180 \
        "https://kojipkgs.fedoraproject.org/packages/kernel/$version/$release/data/signed/$key_id/aarch64/$package.rpm" \
        --output "$rpm"
fi
test "$(rpm -qp --qf '%{VERSION}-%{RELEASE}.%{ARCH}' "$rpm")" = "$kernel"
verification=$(rpmkeys --verbose --checksig "$rpm")
printf '%s\n' "$verification"
grep -Eiq "signature, .*($fingerprint|${fingerprint: -8}): OK$" <<<"$verification"

(
    cd "$scratch"
    rpm2cpio "$rpm" | cpio -idm --quiet "./lib/modules/$kernel/dtb/broadcom/$board"
)

source="$scratch/lib/modules/$kernel/dtb/broadcom/$board"
test "$(od -An -tx1 -N4 "$source" | tr -d '[:space:]')" = d00dfeed

# OSTree emits a GRUB-compatible devicetree entry for this exact filename.
install -m 0644 "$source" "$module_dir/devicetree"
