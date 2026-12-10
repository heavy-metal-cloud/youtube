#!/usr/bin/env bash
echo "Running commands on proxmox01..."

echo "Creating the workers VMs on Proxmox01..."
qm clone 1000 110 --name k3s-worker-01-01 --full true
sleep 5
qm set 110 --ipconfig0 ip=192.168.3.110/24,gw=192.168.3.1
qm set 110 --nameserver 192.168.3.2
qm start 110

sleep 5

qm clone 1000 111 --name k3s-worker-01-02 --full true
sleep 5
qm set 111 --ipconfig0 ip=192.168.3.111/24,gw=192.168.3.1
qm set 111 --nameserver 192.168.3.2
qm start 111


