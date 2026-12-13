#!/bin/bash
set -euo pipefail
# Executar como root no Debian 13.
test "$EUID" = 0
grep -q '^/dev/sda3 ' /proc/swaps
tmp=$(mktemp -d)
trap 'rm -f "$tmp/key" "$tmp/key.gpg"; rmdir "$tmp"' EXIT
curl -fsSL https://apt.releases.hashicorp.com/gpg -o "$tmp/key"
gpg --dearmor -o "$tmp/key.gpg" "$tmp/key"
install -m644 "$tmp/key.gpg" /usr/share/keyrings/ks-hashicorp.gpg
echo 'deb [signed-by=/usr/share/keyrings/ks-hashicorp.gpg] https://apt.releases.hashicorp.com trixie main' > /etc/apt/sources.list.d/ks-hashicorp.list
apt-get update
apt-get install --no-remove -y terraform ansible systemd-zram-generator
install -d /etc/systemd/zram-generator.conf.d
cat > /etc/systemd/zram-generator.conf.d/ks-swap.conf <<'CONF'
[zram0]
zram-size = ram / 2
swap-priority = 100
CONF
cat > /etc/systemd/system/ks-ksm.service <<'UNIT'
[Unit]
Description=Ativa KSM para o Kubestronaut Lab
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo 1 > /sys/kernel/mm/ksm/run'
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now ks-ksm.service
systemctl start dev-zram0.swap
grep '^/dev/sda3 ' /proc/swaps
grep '^/dev/zram0 ' /proc/swaps
grep -x 1 /sys/kernel/mm/ksm/run
terraform version
ansible --version
free -m
