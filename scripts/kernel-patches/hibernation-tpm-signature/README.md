# TPM-signed hibernation (Ubuntu 7.0 backport)

Matthew Garrett's RFC series, message-id
`20261008132532.1155166-1-matthewg@nvidia.com` (17 patches, October 2026).
Fetched with b4 0.14.3 and backported onto Ubuntu tag `Ubuntu-7.0.0-44.44`
(commit `70d93713221b617bdb0f55289ffb52b99f2038cf`).

The series enables `CONFIG_HIBERNATION_TPM_SIGNATURE`: the kernel creates a
TPM signing key, signs the hibernation image, and refuses to resume an image
it did not sign. That is enough for integrity lockdown. The image is not
encrypted, so confidentiality lockdown still blocks hibernation.
`CONFIG_TPM_HIBERNATE_INSECURE` must stay off.

## Porting notes

- `git am --3way` does not work on a depth-1 clone of the Ubuntu tree. These
  patches are the resolved result and apply with plain `git am`.
- TPM2 command codes, structures, and return codes live in
  `include/linux/tpm.h`. The RFC still edits `include/linux/tpm_command.h`.
- New TPM commands use the stack `struct tpm_buf` API
  (`tpm_buf_init(&buf, tag, ordinal)`, `tpm_buf_destroy`) and
  `tpm_buf_append_handle(chip, buf, handle)`. Overflow is `TPM_BUF_OVERFLOW`.
  Patch 0018 is that backport fix; it is not part of the RFC.
- `TPM2_NULL_NAME_SIZE` is defined as `TPM2_NAME_SIZE` (34).
- The stock `vmlinuz-7.0.0-44-generic` has no `.sbat` section. Do not invent
  one. `scripts/signed-hibernate-kernel` copies `.sbat` only when it exists.
- Ubuntu's `tpm_buf_append_name()` records a name's length only when it reads
  the name itself. `CreateLoaded` passes the null primary's name in, so the
  session HMAC used an uninitialized length and the TPM returned `0x9a2`
  (session bad auth, printed as 2466). Patch 0020 sizes a caller-supplied name.

The NV index in the series is a placeholder. Re-vendor when a later revision
of the series changes the on-disk format.
