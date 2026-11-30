# Image repository instructions

- Preserve common-before-host build ordering and exact-revision Skillet artifact
  consumption. Signing remains in the image publication jobs.
- Validate workflow changes with actionlint as well as YAML parsing and shell
  checks. Context availability depends on the workflow key; syntax checks alone
  do not validate GitHub expressions. Use the container pinned in
  `.github/workflows/workflow-lint.yml`; no workstation installation is needed.
- Keep generated bundles and private inputs out of Git.
- Check out devmachine's master branch once per build and record its full
  commit. Build every Skillet bundle from that checkout. Preserve clean-tree,
  binary identity, artifact transport, and bundle verification.
- Changes to early-boot dependencies must reach the shipped initramfs, not just
  the installed root filesystem. Regenerate it during image construction and
  verify encrypted-root boot separately from userspace/package tests.
