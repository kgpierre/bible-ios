#!/bin/zsh
# Watches simulator processes for network activity while tests drive them.
# Two independent signals:
#  1. lsof: internet sockets (TCP/UDP, IPv4/IPv6) held by matching processes, sampled every 0.2 s.
#  2. The simulator's unified log: libnetwork / CFNetwork / DNS activity attributed to those processes,
#     which records short-lived connections that sampling could miss.
# Usage: netwatch.sh <simulator-udid> <output-dir> <pgrep -f regex> <log process-image substring>...
udid=$1; out=$2; procre=$3; shift 3
mkdir -p "$out"; : > "$out/lsof.log"; : > "$out/pids.log"
pred=""
for img in "$@"; do pred="${pred:+$pred OR }processImagePath CONTAINS \"$img\""; done
xcrun simctl spawn "$udid" log stream --style compact --level debug \
  --predicate "($pred) AND (subsystem BEGINSWITH \"com.apple.network\" OR subsystem BEGINSWITH \"com.apple.CFNetwork\" OR subsystem BEGINSWITH \"com.apple.mDNSResponder\" OR subsystem BEGINSWITH \"com.apple.nsurlsession\" OR eventMessage CONTAINS[c] \"nw_connection\" OR eventMessage CONTAINS[c] \"nw_endpoint\" OR eventMessage CONTAINS \"Task <\")" \
  > "$out/netlog.log" 2>&1 &
logpid=$!
trap 'kill $logpid 2>/dev/null; exit 0' TERM INT
typeset -A seen
while true; do
  for pid in $(pgrep -f "$procre"); do
    if [[ -z ${seen[$pid]} ]]; then seen[$pid]=1; echo "$(date +%T) $pid $(ps -o command= -p $pid)" >> "$out/pids.log"; fi
    lsof -nP -a -p $pid -i 2>/dev/null | tail -n +2 | sed "s/^/$(date +%T) /" >> "$out/lsof.log"
  done
  sleep 0.2
done
