#!/bin/bash
# Supervision de Simple App GR4 depuis le poste : santé par le répartiteur + état des membres, avec l'heure.
# Usage : bash superviser.sh [intervalle en secondes, 10 par défaut]
export OS_CLOUD=GR4-LAB
export PATH="$HOME/.local/bin:$PATH"
FIP_LB=57.129.72.118
POOL=GR4-LAB-pool-web
JOURNAL="$HOME/gr4-supervision/supervision.log"
INTERVALLE=${1:-10}
avant=OK
while true; do
  heure=$(date '+%F %T')
  code=$(curl -sk -o /dev/null -m 5 -w '%{http_code}' "https://${FIP_LB}/health")
  membres=$(openstack loadbalancer member list "$POOL" -f value -c name -c operating_status 2>&1 \
    | sed 's/GR4-LAB-ins-//' | paste -sd ' ')
  etat=OK
  [ "$code" != 200 ] && etat=ALERTE
  grep -qE 'ERROR|OFFLINE|NO_MONITOR|DRAINING|rror' <<< "$membres" && etat=ALERTE
  ligne="$heure $etat health=$code membres: $membres"
  echo "$ligne" | tee -a "$JOURNAL"
  if [ "$etat" != "$avant" ]; then
    command -v notify-send >/dev/null && notify-send "Supervision GR4 : $etat" "$ligne"
    avant=$etat
  fi
  sleep "$INTERVALLE"
done
