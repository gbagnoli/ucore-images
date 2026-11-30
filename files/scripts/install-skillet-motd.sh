#!/usr/bin/env bash
set -euo pipefail
umask 022

version=$(/usr/bin/skillet --version)
install -d -m 0755 /usr/lib/motd.d
printf '%s\n' "$version" > /usr/lib/motd.d/30-skillet.motd
