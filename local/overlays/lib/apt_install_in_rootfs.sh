#!/bin/bash
# Install packages into an L4T rootfs with apt.
#
# Usage: apt_install_in_rootfs.sh <L4T_rootfs_path> <package>
#   package: a plain package name (e.g. ufw), or a path to a local .deb file
#
# apt runs inside the rootfs (arm64 chroot through qemu-user-static), so it uses
# the rootfs's own apt sources: the package and its dependencies come from the
# Ubuntu/NVIDIA release of the selected JetPack, not from the host.
set -o pipefail
set -e

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <L4T_rootfs_path> <package>"
    exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Error: $0 must be run as root."
    exit 1
fi

if [[ ! -d $1 ]]; then
    echo "Error: L4T_rootfs_path does not exist: $1"
    exit 1
fi

# Everything below changes files inside the rootfs: with / it would change the host itself
rootfs=$(realpath "$1")
if [[ $rootfs == "/" ]]; then
    echo "Error: refusing to use / as the L4T rootfs."
    exit 1
fi
package=$2

# A .deb file must exist. Anything else must be a plain package name (Debian rules:
# lowercase letters, digits, + - . and no leading "-"), so it can never become an apt option.
if [[ $package == *.deb ]]; then
    if [[ ! -f $package ]]; then
        echo "Error: .deb file not found: $package"
        exit 1
    fi
elif [[ ! $package =~ ^[a-z0-9][a-z0-9+.-]*$ ]]; then
    echo "Error: invalid package entry '$package'"
    exit 1
fi

qemu_rootfs=$rootfs/usr/bin/qemu-aarch64-static
resolv=$rootfs/etc/resolv.conf
resolv_backup=$rootfs/etc/resolv.conf.dcs_apt.bak
# apt reads the source lists from this copy (path inside the rootfs)
sources_dir=/tmp/dcs_apt_sources.list.d
# .deb files are copied here (path inside the rootfs): the host path does not exist in the chroot
debs_dir=/tmp/dcs_apt_debs

qemu_copied=false
resolv_changed=false
apt_used=false
mounted=()

cleanup() {
    set +e
    if [[ $apt_used == true ]]; then
        run_in_rootfs apt-get clean
        find "$rootfs/var/lib/apt/lists" -type f ! -name lock -delete
        rm -f "$rootfs"/var/cache/swcatalog/cache/*.xb
    fi
    if [[ $resolv_changed == true ]]; then
        rm -f "$resolv"
        [[ -e $resolv_backup || -L $resolv_backup ]] && mv "$resolv_backup" "$resolv"
    fi
    rm -rf "$rootfs$sources_dir" "$rootfs$debs_dir"
    [[ $qemu_copied == true ]] && rm -f "$qemu_rootfs"
    # Reverse order: unmount the last mount first
    for (( i=${#mounted[@]}-1; i>=0; i-- )); do
        umount "${mounted[i]}" || umount -l "${mounted[i]}"
    done
}
trap cleanup EXIT

# Run a command inside the rootfs, with a clean environment instead of the host's
run_in_rootfs() {
    chroot "$rootfs" /usr/bin/env -i \
        PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
        HOME=/root LC_ALL=C DEBIAN_FRONTEND=noninteractive \
        "$@"
}

# The rootfs's binaries are arm64: on an x86 host they run through qemu
# (apply_binaries.sh copies qemu in too, but removes it when it finishes)
if [[ $(uname -m) != aarch64 && ! -e $qemu_rootfs ]]; then
    qemu_copied=true
    cp /usr/bin/qemu-aarch64-static "$qemu_rootfs"
fi

# apt needs /proc, /dev (e.g. /dev/null) and /dev/pts (terminal for dpkg's log and package scripts).
# /dev/pts is a separate mount, the bind of /dev does not include it.
for dir in /proc /dev /dev/pts; do
    if ! mountpoint -q "$rootfs$dir"; then
        mount --bind "$dir" "$rootfs$dir"
        mounted+=("$rootfs$dir")
    fi
done

# DNS: the rootfs's resolv.conf links to systemd-resolved's file, which does not exist
# in the chroot. Use a copy of the host's, the original is restored in cleanup.
if [[ -e $resolv || -L $resolv ]]; then
    mv "$resolv" "$resolv_backup"
fi
resolv_changed=true
cp -L /etc/resolv.conf "$resolv"

# NVIDIA's apt source list contains a <SOC> placeholder, filled in on the device.
# Use t234 (Orin) in a copy that only this apt run reads, the rootfs keeps its file.
mkdir -p "$rootfs$sources_dir"
cp -a "$rootfs/etc/apt/sources.list.d/." "$rootfs$sources_dir/"
find "$rootfs$sources_dir" -type f -exec sed -i 's/<SOC>/t234/g' {} +

apt_opts=(-o "Dir::Etc::SourceParts=$sources_dir")

apt_used=true
run_in_rootfs apt-get "${apt_opts[@]}" update

# A package name goes to apt as it is. A .deb is copied into the rootfs and given by its
# path there (apt needs a path with a "/" to treat it as a file, not as a package name).
if [[ $package == *.deb ]]; then
    mkdir -p "$rootfs$debs_dir"
    cp "$package" "$rootfs$debs_dir/"
    package=$debs_dir/$(basename "$package")
fi

run_in_rootfs apt-get "${apt_opts[@]}" install -y "$package"

