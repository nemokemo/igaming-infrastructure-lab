#!/usr/bin/env bash
set -u
resource=$1
port=$2
while true; do
  kubectl -n igaming port-forward --address 127.0.0.1 "$resource" "$port"
  sleep 1
done
