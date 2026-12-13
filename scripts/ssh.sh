#!/bin/bash
set -eu
case "$1" in cp) ip=10;; w1) ip=11;; w2) ip=12;; *) exit 2;; esac
shift
exec ssh -i state/ks.key -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=state/ks-known student@192.168.160.$ip "$@"
