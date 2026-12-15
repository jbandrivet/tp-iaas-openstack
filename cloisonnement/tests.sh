#!/bin/bash
# Tests de cloisonnement GR4, depuis le poste. Lecture seule.
export OS_CLOUD=GR4-LAB
FIP_WEB1=57.129.111.192
echo "== Référence (doit réussir)"
nc -vz -w5 $FIP_WEB1 22 2>&1 | tail -1
ssh gr4-lab-ins-web1 'source ~/pg/db.env; nc -vz -w5 $DB_HOST $DB_PORT 2>&1 | tail -1; nc -vz -w5 10.4.10.143 2049 2>&1 | tail -1'
echo "== 1. SSH vers web1 depuis une adresse hors ADMIN_CIDR (web2, sortie par la Gateway)"
ssh gr4-lab-ins-web2 'echo "adresse de sortie : $(curl -s -m5 https://api.ipify.org)"; nc -vz -w5 57.129.111.192 22 2>&1 | tail -1'
echo "== 2. Port 8080 de web1 depuis Internet"
nc -vz -w5 $FIP_WEB1 8080 2>&1 | tail -1
echo "== 3. Accès direct à web2 depuis le poste"
nc -vz -w5 10.4.10.12 22 2>&1 | tail -1
echo "== 4. Base managée depuis le poste"
H=$(ssh gr4-lab-ins-web1 'source ~/pg/db.env; echo $DB_HOST'); nc -vz -w5 "$H" 20184 2>&1 | tail -1
echo "== 5. Partage NFS depuis le poste"
nc -vz -w5 10.4.10.143 2049 2>&1 | tail -1
