#!/usr/bin/env bash
echo "Running commands on proxmox03..."

echo "Creating the workers VMs on Proxmox03..."
qm clone 3000 310 --name k3s-worker-03-01 --full true
sleep 5
qm set 310 --ipconfig0 ip=192.168.3.130/24,gw=192.168.3.1
qm set 310 --nameserver 192.168.3.2
qm start 310

sleep 5

qm clone 3000 311 --name k3s-worker-03-02 --full true
sleep 5
qm set 311 --ipconfig0 ip=192.168.3.131/24,gw=192.168.3.1
qm set 311 --nameserver 192.168.3.2
qm start 311