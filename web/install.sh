#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p state "$HOME/.config/systemd/user"
(cd web && go build -p 2 -trimpath -o ../state/ks-web .)
cat >"$HOME/.config/systemd/user/ks-web.service" <<UNIT
[Unit]
Description=Kubestronaut Lab
[Service]
WorkingDirectory=$PWD
ExecStart=$PWD/state/ks-web
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin
Environment=GOMEMLIMIT=48MiB
UMask=0077
Restart=on-failure
RestartSec=5
[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user enable ks-web.service
systemctl --user restart ks-web.service
curl --retry 5 --retry-connrefused -fsS http://127.0.0.1:8787/ -o /dev/null
echo 'http://127.0.0.1:8787'
echo 'Consulte a chave com cat ~/.config/ks-lab/token'
