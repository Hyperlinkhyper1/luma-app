#!/usr/bin/env bash
# Keeps the containers off the home network and off this host.
#
#   sudo bash harden-docker-network.sh          # apply, now and at every boot
#   sudo bash harden-docker-network.sh --undo   # take it all out again
#
# Docker lets every container open connections to whatever the host can reach:
# the router's admin page, every device on the LAN, the tailnet, and this
# machine's own SSH port. Someone who breaks into a container that faces the
# internet could go on from there. With these rules a container can only start
# connections to the internet and to containers on its own networks.
#
# ufw cannot do this: Docker's forwarding rules come before its own. The rules
# go in DOCKER-USER, the chain Docker leaves to the operator, and in front of
# INPUT for the host itself. Name lookups keep working, because Docker does
# those from the host. So do connections made *to* a container (Caddy's ports),
# since only new connections from one are refused.
set -euo pipefail

UNIT=/etc/systemd/system/luma-docker-network.service
INSTALLED=/usr/local/sbin/luma-docker-network
PRIVATE="10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10 169.254.0.0/16"
BRIDGES="docker0 br-+"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run this with sudo." >&2
  exit 1
fi

ipt() { iptables -w 10 "$@"; }

remove_rules() {
  local chain
  while ipt -D DOCKER-USER -j LUMA-FORWARD 2>/dev/null; do :; done
  while ipt -D INPUT -j LUMA-INPUT 2>/dev/null; do :; done
  for chain in LUMA-FORWARD LUMA-INPUT; do
    ipt -F "$chain" 2>/dev/null || true
    ipt -X "$chain" 2>/dev/null || true
  done
}

apply_rules() {
  local bridge net
  remove_rules
  ipt -N LUMA-FORWARD
  ipt -A LUMA-FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
  # Between containers: Docker's own rules decide.
  for bridge in $BRIDGES; do ipt -A LUMA-FORWARD -o "$bridge" -j RETURN; done
  for bridge in $BRIDGES; do
    for net in $PRIVATE; do
      ipt -A LUMA-FORWARD -i "$bridge" -d "$net" -j REJECT
    done
  done
  ipt -N LUMA-INPUT
  ipt -A LUMA-INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
  for bridge in $BRIDGES; do ipt -A LUMA-INPUT -i "$bridge" -j REJECT; done
  # Last, so traffic never meets a half-filled chain.
  ipt -I DOCKER-USER 1 -j LUMA-FORWARD
  ipt -I INPUT 1 -j LUMA-INPUT
}

case "${1:-}" in
  --apply) # what the service runs at boot
    apply_rules ;;
  --undo)
    systemctl disable "$(basename "$UNIT")" 2>/dev/null || true
    rm -f "$UNIT" "$INSTALLED"
    systemctl daemon-reload
    remove_rules
    echo "Removed. Containers can reach the LAN and this host again." ;;
  "")
    # A root-owned copy: a service running as root must not run a file from a
    # checkout that another account can change.
    install -o root -g root -m 755 "$0" "$INSTALLED"
    cat >"$UNIT" <<UNIT_EOF
[Unit]
Description=Keep Docker containers off the LAN and the host (luma)
After=docker.service ufw.service
Requires=docker.service
PartOf=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$INSTALLED --apply

[Install]
WantedBy=multi-user.target docker.service
UNIT_EOF
    systemctl daemon-reload
    systemctl enable "$(basename "$UNIT")"
    systemctl restart "$(basename "$UNIT")"
    echo "Applied, and set to come back at every boot." ;;
  *)
    echo "Usage: sudo bash $0 [--undo]" >&2
    exit 2 ;;
esac
