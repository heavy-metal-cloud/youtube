#!/usr/bin/env bash
echo "Running commands on proxmox02..."

echo "Creating the workers VMs on Proxmox02..."
qm clone 2000 210 --name k3s-worker-02-01 --full true
sleep 5
qm set 210 --ipconfig0 ip=192.168.3.120/24,gw=192.168.3.1
qm set 210 --nameserver 192.168.3.2
qm start 210

sleep 5

qm clone 2000 211 --name k3s-worker-02-02 --full true
sleep 5
qm set 211 --ipconfig0 ip=192.168.3.121/24,gw=192.168.3.1
qm set 211 --nameserver 192.168.3.2
qm start 211