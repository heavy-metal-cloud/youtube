.#!/usr/bin/env bash
echo "Creating the control-plane nodes..."
qm clone 1138 1501 --name k3s-cp-01 --full true --target proxmox01
sleep 5
qm set 1501 --ipconfig0 ip=192.168.3.101/24,gw=192.168.3.1
qm set 1501 --nameserver 192.168.3.2
qm start 1501

### We're setting up the control plane on proxmox02 and will then move it over to another node
qm clone 1138 1502 --name k3s-cp-02 --full true --target proxmox01
sleep 5
qm set 1502 --ipconfig0 ip=192.168.3.102/24,gw=192.168.3.1
qm set 1502 --nameserver 192.168.3.2

### We're setting up the control plane on proxmox03 and will then move it over to another node
qm clone 1138 1503 --name k3s-cp-03 --full true --target proxmox01
sleep 5
qm set 1503 --ipconfig0 ip=192.168.3.103/24,gw=192.168.3.1
qm set 1503 --nameserver 192.168.3.2

echo "Migrating the Control plane VMs out to all Proxmox nodes"
qm migrate 1502 proxmox02
qm migrate 1503 proxmox03