#!/usr/bin/env bash
# A made-up server to try the modules on: the files of tests/server and commands that answer from saved text.
# It lives in a folder of its own, so this machine is neither read nor changed.
#   tests/server.sh make DIR          builds it in DIR
#   tests/server.sh do DIR COMMAND    runs a command on it as root, in its own process and mount space
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; repo="$(dirname "${here}")"
root="$2/root"

if [[ "$1" == "do" ]]; then
    shift 2
    exec unshare -m -p --fork bash -c '
        mount -t proc proc "$0/proc"; mount --bind /dev "$0/dev"
        exec chroot "$0" /usr/bin/env -i PATH=/usr/local/bin:/usr/bin LC_ALL=C TERM="${TERM:-dumb}" HOME=/root bash -c "cd /root/KWT5h13ld; $1"' "${root}" "$*"
fi

PATH=/usr/bin:/bin:/usr/sbin:/sbin
rm -rf "${root}"; mkdir -p "${root}"/{usr/bin,usr/local/bin,proc,dev,tmp,run,boot/grub,var/run,var/log,var/spool/cron,home/deploy/.ssh,home/reports,root/KWT5h13ld,etc}
# ---- real tools: they are copied with the libraries they need
for tool in bash echo env cat cp rm stat head tail cut tr date mkdir dirname basename whoami wc grep sed awk find sort xargs ls uniq tee seq chmod touch paste comm getent jq openssl timeout base64 sleep id; do
    file="$(type -P "${tool}")" || continue
    cp -L "${file}" "${root}/usr/bin/${tool}"
    for lib in $(ldd "${file}" 2>/dev/null | grep -oE '/[^ ]+'); do
        mkdir -p "${root}$(dirname "${lib}")"; [[ -e "${root}${lib}" ]] || cp -L "${lib}" "${root}${lib}"
    done
done
# ---- its files
cp -r "${here}/server/etc/." "${root}/etc/"; cp "${here}/server/log/"* "${root}/var/log/"
cp -r "${repo}/kwt5h13ld.sh" "${repo}/modules" "${root}/root/KWT5h13ld/"
printf 'ssh-ed25519 AAAAmade-up-key-one deploy@laptop\nssh-ed25519 AAAAmade-up-key-two deploy@office\n' > "${root}/home/deploy/.ssh/authorized_keys"
: > "${root}/boot/grub/grub.cfg"; : > "${root}/etc/ssh/ssh_host_ed25519_key"; : > "${root}/usr/bin/passwd"; : > "${root}/usr/bin/su"
chown -R 0:0 "${root}/etc" "${root}/var" "${root}/boot"; chown -R 1000:1000 "${root}/home/deploy"; chown -R 1001:1001 "${root}/home/reports"
find "${root}/etc" "${root}/var" -type d -exec chmod 755 {} +; find "${root}/etc" "${root}/var" -type f -exec chmod 644 {} +
chmod 1777 "${root}/tmp"; chmod 640 "${root}/etc/shadow" "${root}/etc/gshadow" "${root}/var/log/auth.log"; chmod 600 "${root}/etc/ssh/ssh_host_ed25519_key" "${root}/home/deploy/.ssh/authorized_keys"
chmod 444 "${root}/boot/grub/grub.cfg"; chmod 4755 "${root}/usr/bin/passwd" "${root}/usr/bin/su"
touch -d '2026-03-01' "${root}/etc/os-release"; touch -d '2026-11-30' "${root}/etc/systemd/system/shop.service"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "${root}/var/run/docker.sock"; chmod 660 "${root}/var/run/docker.sock"
# ---- the commands that answer from saved text
for file in "${here}/server/answers/"*; do
    cp "${file}" "${root}/usr/local/bin/$(basename "${file}")"; chmod 755 "${root}/usr/local/bin/$(basename "${file}")"
done
