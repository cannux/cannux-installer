#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Tests the installer helper scripts in scripts/ against fake systems in a temporary folder,
# with stand-ins for chroot, mount and umount, so nothing on this computer is changed and no
# root access is needed. The scripts are run with sh, so the test doesn't depend on the file mode
# git recorded for them (the package sets it when it is built).
set -eu

here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "ok - $1"; }
fail() { echo "not ok - $1"; failures=$((failures + 1)); }

# Stand-ins: chroot runs the command with ROOT recorded in a log, apt-get succeeds or fails as
# told, mount and umount only log.
mkdir -p "$work/bin"
cat > "$work/bin/chroot" <<'STUB'
#!/bin/sh
root=$1; shift
echo "chroot $*" >> "$STUB_LOG"
case "$1" in
    sh) [ -e "$root/usr/sbin/grub-install" ] ;;
    apt-get)
        case " $* " in
            *" -o Dir::Etc::SourceList="*)
                cat "$root/tmp/cannux-installer.list" >> "$STUB_LOG"
                [ "${STUB_MEDIUM_APT:-ok}" = ok ] ;;
            *) [ "${STUB_NETWORK_APT:-ok}" = ok ] ;;
        esac ;;
    *) "$@" ;;
esac
STUB
# shellcheck disable=SC2016 # expanded when the stand-ins run
printf '#!/bin/sh\necho "mount $*" >> "$STUB_LOG"\n' > "$work/bin/mount"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "umount $*" >> "$STUB_LOG"\n' > "$work/bin/umount"
chmod +x "$work/bin/"*
PATH="$work/bin:$PATH"
export PATH

new_root() {
    rm -rf "$work/root" "$work/medium" "$work/efi"
    mkdir -p "$work/root/usr/lib/modules/6.12.57+deb13-amd64" "$work/root/boot" \
             "$work/root/usr/sbin" "$work/root/tmp" "$work/medium/live"
    : > "$work/root/usr/sbin/grub-install"
    STUB_LOG="$work/log"
    : > "$STUB_LOG"
    export STUB_LOG
}

export CANNUX_LIVE_MEDIUM="$work/medium"
export CANNUX_EFI_DIR="$work/efi"
kver=6.12.57+deb13-amd64

# copy-kernel
new_root
echo kernel > "$work/medium/live/vmlinuz-$kver"
if sh "$here/scripts/copy-kernel" "$work/root" >/dev/null && [ "$(cat "$work/root/boot/vmlinuz-$kver")" = kernel ]; then
    pass "copy-kernel copies a missing kernel from the live medium"
else fail "copy-kernel copies a missing kernel from the live medium"; fi

new_root
echo installed > "$work/root/boot/vmlinuz-$kver"
echo medium > "$work/medium/live/vmlinuz-$kver"
if sh "$here/scripts/copy-kernel" "$work/root" >/dev/null && [ "$(cat "$work/root/boot/vmlinuz-$kver")" = installed ]; then
    pass "copy-kernel leaves a kernel already in /boot alone"
else fail "copy-kernel leaves a kernel already in /boot alone"; fi

new_root
if sh "$here/scripts/copy-kernel" "$work/root" >/dev/null 2>&1; then
    fail "copy-kernel fails when the kernel is nowhere"
else pass "copy-kernel fails when the kernel is nowhere"; fi

# bootloader-packages
new_root
mkdir -p "$work/efi" "$work/medium/dists/trixie/main"
ln -s trixie "$work/medium/dists/stable"
if sh "$here/scripts/bootloader-packages" "$work/root" >/dev/null \
   && grep -q "install -y --no-install-recommends grub-efi-amd64 grub-efi-amd64-signed shim-signed" "$work/log" \
   && grep -q "Dir::Etc::SourceList" "$work/log" \
   && grep -qx "deb \[trusted=yes\] file:/run/cannux-installer-medium trixie main" "$work/log" \
   && ! grep -q "^chroot apt-get update$" "$work/log"; then
    pass "bootloader-packages installs the EFI packages from the live medium"
else fail "bootloader-packages installs the EFI packages from the live medium"; cat "$work/log"; fi
if [ ! -e "$work/root/run/cannux-installer-medium" ] && [ ! -e "$work/root/tmp/cannux-installer.list" ] \
   && grep -q "^umount " "$work/log"; then
    pass "bootloader-packages cleans up after using the live medium"
else fail "bootloader-packages cleans up after using the live medium"; fi

new_root
if sh "$here/scripts/bootloader-packages" "$work/root" >/dev/null \
   && grep -q "install -y --no-install-recommends grub-pc" "$work/log" \
   && ! grep -q "Dir::Etc::SourceList" "$work/log"; then
    pass "bootloader-packages installs grub-pc from the network on a BIOS computer without a medium archive"
else fail "bootloader-packages installs grub-pc from the network on a BIOS computer without a medium archive"; cat "$work/log"; fi

new_root
mkdir -p "$work/medium/dists/trixie"
if STUB_MEDIUM_APT=fail sh "$here/scripts/bootloader-packages" "$work/root" >/dev/null \
   && grep -q "SourceList=/tmp/cannux-installer.list .* update" "$work/log" \
   && grep -qx "chroot apt-get install -y --no-install-recommends grub-pc" "$work/log"; then
    pass "bootloader-packages falls back to the network when the medium fails"
else fail "bootloader-packages falls back to the network when the medium fails"; cat "$work/log"; fi

new_root
if STUB_NETWORK_APT=fail sh "$here/scripts/bootloader-packages" "$work/root" 2>"$work/err" >/dev/null \
   && grep -q "sudo apt install grub-pc" "$work/err"; then
    pass "bootloader-packages warns, without failing the install, when no packages can be had"
else fail "bootloader-packages warns, without failing the install, when no packages can be had"; fi

new_root
rm "$work/root/usr/sbin/grub-install"
if sh "$here/scripts/bootloader-packages" "$work/root" >/dev/null 2>&1; then
    fail "bootloader-packages fails when grub-install is missing"
else pass "bootloader-packages fails when grub-install is missing"; fi

# encryption-keyfile
new_root
if sh "$here/scripts/encryption-keyfile" "$work/root" >/dev/null && [ ! -e "$work/root/etc/initramfs-tools" ]; then
    pass "encryption-keyfile changes nothing on an unencrypted install"
else fail "encryption-keyfile changes nothing on an unencrypted install"; fi

new_root
mkdir -p "$work/root/usr/share/initramfs-tools/hooks" "$work/root/etc/cryptsetup-initramfs"
: > "$work/root/usr/share/initramfs-tools/hooks/cryptroot"
printf '#KEYFILE_PATTERN=\n' > "$work/root/etc/cryptsetup-initramfs/conf-hook"
: > "$work/root/crypto_keyfile.bin"
sh "$here/scripts/encryption-keyfile" "$work/root" >/dev/null
sh "$here/scripts/encryption-keyfile" "$work/root" >/dev/null
if [ "$(grep -c '^KEYFILE_PATTERN="/crypto_keyfile.bin"$' "$work/root/etc/cryptsetup-initramfs/conf-hook")" -eq 1 ] \
   && grep -q '^UMASK=0077$' "$work/root/etc/initramfs-tools/conf.d/cannux-keyfile" \
   && [ "$(stat -c %a "$work/root/crypto_keyfile.bin")" = 600 ]; then
    pass "encryption-keyfile sets up the key file once, even when run twice"
else fail "encryption-keyfile sets up the key file once, even when run twice"; fi

new_root
: > "$work/root/crypto_keyfile.bin"
if sh "$here/scripts/encryption-keyfile" "$work/root" >/dev/null 2>&1; then
    fail "encryption-keyfile fails when cryptsetup-initramfs is missing"
else pass "encryption-keyfile fails when cryptsetup-initramfs is missing"; fi

# check-boot-layout, with stand-ins for findmnt (which device a folder is on, from STUB_ROOT_DEV
# and STUB_BOOT_DEV) and lsblk (the device types under a device, from STUB_CRYPT: the devices
# that are encrypted, separated by spaces).
cat > "$work/bin/findmnt" <<'STUB'
#!/bin/sh
for target; do :; done
case "$target" in
    */boot) echo "${STUB_BOOT_DEV:-$STUB_ROOT_DEV}" ;;
    *) echo "$STUB_ROOT_DEV" ;;
esac
STUB
cat > "$work/bin/lsblk" <<'STUB'
#!/bin/sh
for dev; do :; done
case " $STUB_CRYPT " in
    *" $dev "*) printf 'crypt\npart\ndisk\n' ;;
    *) printf 'part\ndisk\n' ;;
esac
STUB
chmod +x "$work/bin/findmnt" "$work/bin/lsblk"

check_layout() { sh "$here/scripts/check-boot-layout" "$work/root" >/dev/null 2>&1; }

if STUB_ROOT_DEV=/dev/vda2 STUB_CRYPT="" check_layout; then
    pass "check-boot-layout accepts an unencrypted system without a separate /boot"
else fail "check-boot-layout accepts an unencrypted system without a separate /boot"; fi

if STUB_ROOT_DEV=/dev/mapper/luks-1 STUB_BOOT_DEV=/dev/vda1 STUB_CRYPT=/dev/mapper/luks-1 check_layout; then
    pass "check-boot-layout accepts an encrypted system with its own /boot"
else fail "check-boot-layout accepts an encrypted system with its own /boot"; fi

if STUB_ROOT_DEV=/dev/mapper/luks-1 STUB_CRYPT=/dev/mapper/luks-1 check_layout; then
    fail "check-boot-layout stops an encrypted system without a separate /boot"
else pass "check-boot-layout stops an encrypted system without a separate /boot"; fi

if STUB_ROOT_DEV=/dev/mapper/luks-1 STUB_BOOT_DEV=/dev/mapper/luks-2 STUB_CRYPT="/dev/mapper/luks-1 /dev/mapper/luks-2" check_layout; then
    fail "check-boot-layout stops an encrypted /boot"
else pass "check-boot-layout stops an encrypted /boot"; fi

# account-picture
new_root
mkdir -p "$work/root/etc/skel" "$work/root/usr/share/pixmaps/faces" "$work/root/home/ada" "$work/root/home/bob"
echo debian > "$work/root/etc/skel/.face"
echo tuque > "$work/root/usr/share/pixmaps/faces/cannux-tuque.png"
echo debian > "$work/root/home/ada/.face"
echo mine > "$work/root/home/bob/.face"
if sh "$here/scripts/account-picture" "$work/root" >/dev/null \
   && [ "$(cat "$work/root/home/ada/.face")" = tuque ] && [ "$(cat "$work/root/home/bob/.face")" = mine ]; then
    pass "account-picture replaces Debian's picture and keeps one chosen by the person"
else fail "account-picture replaces Debian's picture and keeps one chosen by the person"; fi

rm "$work/root/usr/share/pixmaps/faces/cannux-tuque.png"
echo debian > "$work/root/home/ada/.face"
if sh "$here/scripts/account-picture" "$work/root" >/dev/null && [ "$(cat "$work/root/home/ada/.face")" = debian ]; then
    pass "account-picture changes nothing without Cannux's picture"
else fail "account-picture changes nothing without Cannux's picture"; fi

# efi-fallback
new_root
mkdir -p "$work/root/boot/efi/EFI/debian" "$work/root/boot/efi/EFI/BOOT" "$work/efi"
echo shim > "$work/root/boot/efi/EFI/debian/shimx64.efi"
echo grub > "$work/root/boot/efi/EFI/debian/grubx64.efi"
echo mok > "$work/root/boot/efi/EFI/debian/mmx64.efi"
echo unsigned-grub > "$work/root/boot/efi/EFI/BOOT/BOOTX64.EFI"
: > "$STUB_LOG"
if CANNUX_EFI_DIR="$work/efi" sh "$here/scripts/efi-fallback" "$work/root" >/dev/null \
   && [ "$(cat "$work/root/boot/efi/EFI/BOOT/BOOTX64.EFI")" = shim ] \
   && [ "$(cat "$work/root/boot/efi/EFI/BOOT/grubx64.efi")" = grub ] \
   && [ "$(cat "$work/root/boot/efi/EFI/BOOT/mmx64.efi")" = mok ] \
   && grep -q "chroot debconf-set-selections" "$STUB_LOG"; then
    pass "efi-fallback puts shim, GRUB and MokManager at the fallback path and keeps them updated"
else fail "efi-fallback puts shim, GRUB and MokManager at the fallback path and keeps them updated"; fi

rm "$work/root/boot/efi/EFI/debian/shimx64.efi"
echo unsigned-grub > "$work/root/boot/efi/EFI/BOOT/BOOTX64.EFI"
if CANNUX_EFI_DIR="$work/efi" sh "$here/scripts/efi-fallback" "$work/root" >/dev/null 2>&1 \
   && [ "$(cat "$work/root/boot/efi/EFI/BOOT/BOOTX64.EFI")" = unsigned-grub ]; then
    pass "efi-fallback leaves the fallback alone without shim"
else fail "efi-fallback leaves the fallback alone without shim"; fi

if CANNUX_EFI_DIR="$work/no-efi" sh "$here/scripts/efi-fallback" "$work/root" >/dev/null \
   && [ "$(cat "$work/root/boot/efi/EFI/BOOT/BOOTX64.EFI")" = unsigned-grub ]; then
    pass "efi-fallback does nothing on BIOS computers"
else fail "efi-fallback does nothing on BIOS computers"; fi

# install-cannux-on-request, with a stand-in for the installer launcher's exec: the script is
# copied with its exec line pointing at a file that records it ran.
sed "s|exec /usr/lib/cannux-installer/install-cannux|echo opened >> $work/opened|" \
    "$here/launcher/install-cannux-on-request" > "$work/on-request"
run_on_request() {
    printf '%s\n' "$1" > "$work/cmdline"
    CANNUX_CMDLINE="$work/cmdline" XDG_RUNTIME_DIR="$work/runtime" sh "$work/on-request"
}
rm -rf "$work/runtime" "$work/opened"; mkdir -p "$work/runtime"
run_on_request "boot=live components quiet splash"
if [ ! -e "$work/opened" ]; then pass "install-cannux-on-request does nothing for Try Cannux"
else fail "install-cannux-on-request does nothing for Try Cannux"; fi
run_on_request "boot=live components quiet splash cannux.install"
run_on_request "boot=live components quiet splash cannux.install"
if [ "$(wc -l < "$work/opened" 2>/dev/null)" -eq 1 ]; then pass "install-cannux-on-request opens the installer once for Install Cannux"
else fail "install-cannux-on-request opens the installer once for Install Cannux"; fi

if [ "$failures" -ne 0 ]; then
    echo "$failures test(s) failed."
    exit 1
fi
echo "All tests passed."
