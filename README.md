# ucore-images

BlueBuild recipes for the home fleet's [uCore](https://github.com/ublue-os/ucore)
images. One repo, one CI pipeline, one shared base — thin per-host images on top.

## Images

| Image | Base | For |
|---|---|---|
| `ucore-common` | `ghcr.io/ublue-os/ucore:stable` | Shared fleet base: extra packages, hardening files, common unit state |
| `ucore-joey` | `ghcr.io/gbagnoli/ucore-common:latest` | Joey's Fedora VM profile |
| `ucore-joey-pi5` | `ghcr.io/ublue-os/ucore:stable` | ARM64 Joey hardware rehearsal |
| `ucore-roberto` | `ghcr.io/ublue-os/ucore:stable` | ARM64 Raspberry Pi 4 with EDK2/ACPI |
| `ucore-clamps` | `ghcr.io/gbagnoli/ucore-common:latest` | clamps, the home server (Beelink Mini S13) |
| `ucore-donbot` | `ghcr.io/gbagnoli/ucore-common:latest` | donbot (was: calculon) |

All images are published to `ghcr.io/gbagnoli/<name>` and signed with cosign.

### Joey on Raspberry Pi 5

The native ARM64 image builds from the same Skillet revision as the VM images
and uses the shared fleet modules. The build extracts the `raspberrypi,5-model-b`
device tree for Joey from the signed Fedora RPM for the image's exact kernel.
OSTree uses the kernel-adjacent `devicetree` file to generate a per-entry DTB
path for GRUB.

The spare NVMe still boots using the initial CoreOS installer and its EFI
device trees. Verify device-tree selection through the installed bootloader
on the spare before using this image for unattended updates.

### What lives here (the OS layer)

- **Packages** (`dnf` module in `ucore-common`): `wol` (Wake-on-LAN sender —
  the old wrapper script is gone, the distro tool replaces it), `et`
  (EternalTerminal server; package name is `et` in Fedora), `glibc-langpack-en`
  (English UTF-8 login/SSH locales), and `btrbk`
  (Btrfs snapshot tool, configured only by hosts that opt in through Skillet),
  `nut` and `nut-client` (native UPS protection for opted-in hosts),
  `postfix` (native SMTP relay), and `cyrus-sasl-plain` (SMTP authentication).
- **Static files** (`files/system/` → `/`): sysctl hardening
  (`etc/sysctl.d/99-hardening.conf`), SSH server/client hardening
  (`etc/ssh/sshd_config`, `etc/ssh/ssh_config`).
- **Unit state** (`systemd` module): `et.service` and `podman-auto-update.timer`
  enabled everywhere. An ET drop-in persists and activates TCP 2022 grants only
  for the standard Tailscale IPv4/IPv6 source ranges in the default firewall zone,
  without a firewall reload; Skillet additionally derives ET LAN grants from
  active hardware NIC addresses/netmasks. SSH TCP 22 retains the base zone's
  source-unrestricted allowance independently of Tailscale, and ET still requires
  SSH authentication. Existing grants
  are retained if policy changes, so remove obsolete grants explicitly. The
  package's daily `btrbk.timer` is masked so opted-in
  hosts use Skillet's guarded hourly timer; `systemd-resolved` masked on clamps and joey
  so Pi-hole owns port 53. `postfix.service` is disabled until Skillet delivers
  and applies encrypted SMTP configuration; a preset preserves that default.
  NUT services and driver enumeration are disabled by default. Skillet owns
  `/etc/ups`, per-host USB selection, loopback listeners and activation.

Donbot additionally ships `gpth` (Google Photos Takeout Helper), `rclone`, `jq`,
GNU Parallel, `rsync`, `tar`, `gzip`, `findutils`, `grep`, `file` and `wget` for
Takeout download/processing scripts. Bash and coreutils come from the base.
The x86_64 upstream `gpth` release and SHA-256 are pinned in
`files/scripts/install-gpth.sh`; update both together. Run `gpth --help` as the
ordinary user to process a Takeout export. No automatic photo processing occurs.
Scripts using a bundled `bin/gpth` continue to use that copy; select `/usr/bin/gpth`
or invoke `gpth` through PATH to use the image version. Configure rclone remotes
and credentials separately as the login user.

### Distrobox on Donbot

Run Distrobox as the login user with rootless Podman. If Podman tries to use
`/run/containers/storage`, add a user override at
`~/.config/containers/storage.conf` if you do not already have one:

```toml
[storage]
driver = "overlay"
```

Check with `distrobox list`. The dotfiles' Ubuntu assembly is available at
`~/.distrobox.ini`. Review it before assembling because it opts into replacing
an existing box with the same name.

### Disposable VMs on Donbot

The Donbot image includes the native libvirt client and QEMU/storage daemons,
QEMU/KVM, passt, OVMF, swtpm, and virt-install. Run Skillet's VM commands as the
login user. Its native backend uses a user session and starts the necessary
daemons on demand. The image does not enable system-wide libvirt for this flow.

After booting the new image, check the native runtime:

```sh
test -r /dev/kvm && test -w /dev/kvm
virsh -c qemu:///session list --all
```

Skillet's source-based smoke workflow also needs the workstation Rust/musl
toolchain, a devmachine checkout, and the normal smoke inputs. Follow the
[Skillet build guide](https://github.com/gbagnoli/devmachine/tree/master/ublue/skillet#build)
and the [smoke VM runbook](https://github.com/gbagnoli/devmachine/blob/master/ublue/skillet/crates/vm/README.md).

### What does NOT live here

Everything with a secret, a hostname, or a fast iteration loop stays in
**skillet**: credentials → podman secrets, per-host values (LAN IPs, domains,
DNS records), quadlets/containers, and private service configuration (Caddy routes, DNS records). Skillet is idempotent, so files baked into the image that it
also manages (sysctl, sshd) simply become no-ops there.

## Skillet artifacts

Each scheduled, manually dispatched, or image-triggered build checks out the
current devmachine `master` commit once. The build summary records that full
commit and the workspace version. CI builds matching static binaries from the
same clean checkout, renders public per-host trees, preserves their modes in
tar archives, and verifies each bundle before building its host image.
Skillet's annotated releases remain available for version tracking.
Generated `files/skillet-<host>` trees are ignored and must not be committed.
Each host image generates an SSH MOTD line from its bundled
`/usr/bin/skillet --version`.

Host images receive `/usr/bin/skillet`, `/usr/bin/skillet-<host>`, caller-selected
btrbk config/ownership marker under `/usr/share/skillet/btrbk`, and vendor
`skillet-btrbk.service`/`.timer` under `/usr/lib/systemd/system`.
`/usr/share/skillet/release.json` records all artifact hashes and modes. General
`/var/usrlocal/bin` delivery and boot-unit references retain operational ownership.
The btrbk module explicitly retires verified legacy overrides and repoints timer
enablement; retain the migration-capable mutable caller for rollback reconciliation.
See the [migration guide](https://github.com/gbagnoli/devmachine/blob/master/ublue/skillet/crates/btrbk/README.md).
Private inputs remain runtime-owned.

For local host image builds, first generate the matching `files/skillet-<host>`
tree from your chosen devmachine commit using the
[image bundle guide](https://github.com/gbagnoli/devmachine/blob/master/ublue/skillet/crates/workstation/docs/image-bundles.md),
then run `bluebuild build recipes/ucore-<host>.yml`. Common image builds need no
Skillet bundle. Missing host bundles intentionally fail rather than silently
building an image without its declared artifacts.

## Setup

1. **Create the GitHub repo** (e.g. `gbagnoli/ucore-images`) and push this.
   Based on [blue-build/template](https://github.com/blue-build/template).

2. **Signing.** Generate a cosign keypair (do this on your own machine):
   ```
   cosign generate-key-pair
   ```
   Commit `cosign.pub` at the repo root, and add the *private* key content as a
   repository secret named `SIGNING_SECRET`. Never commit the private key
   (`.gitignore` already excludes it).

3. **Build ordering.** The per-host images use `ucore-common` as their base
   (`FROM ghcr.io/gbagnoli/ucore-common:latest`). `build-common` and the
   Skillet artifact build may run concurrently; `build-hosts` waits for both, so
   dependents always build on the common image published by the same run.
   Daily scheduled builds pick up new devmachine commits. Dispatch the image
   workflow manually to build sooner.

## Rebasing a host

On a machine already running uCore:

```
# first rebase only (installs the signing policy from the image):
sudo rpm-ostree rebase --reboot ostree-unverified-registry:ghcr.io/gbagnoli/ucore-<host>:latest
# then switch to the signed image:
sudo rpm-ostree rebase --reboot ostree-image-signed:docker://ghcr.io/gbagnoli/ucore-<host>:latest
```

After that, `rpm-ostree upgrade` picks up new builds. Secure Boot still needs
the ublue-os MOK enrolled before the first reboot (these images inherit ublue's
signed kernel/shim).

## Local builds

Install the [BlueBuild CLI](https://blue-build.org/install/), then:

```
bluebuild build recipes/ucore-common.yml
```
