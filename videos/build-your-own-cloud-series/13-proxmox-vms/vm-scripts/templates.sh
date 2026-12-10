#!/usr/bin/env bash
echo "Creating the control-plane template..."
qm create 1138  --name k3s-control-plane-medium \
  --core 2 --cpu cputype=host \
  --memory 4096 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit

sleep 5
cd /mnt/pve/cephfs/template/iso

qm importdisk 1138 ubuntu-24.10-minimal-cloudimg-amd64.img ceph-pool-01
qm set 1138 --scsihw virtio-scsi-pci --scsi0 ceph-pool-01:vm-1138-disk-0,ssd=1
qm disk resize 1138 scsi0 20G
qm set 1138 --boot c --bootdisk scsi0

qm template 1138

sleep 5

echo "Creating the worker template for the 01 Proxmox node..."
qm create 1000  --name k3s-worker-node-medium \
  --core 8 --cpu cputype=host \
  --memory 8192 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit

sleep 5
cd /mnt/pve/cephfs/template/iso

qm importdisk 1000 ubuntu-24.10-minimal-cloudimg-amd64.img local-lvm
qm set 1000 --scsihw virtio-scsi-pci --scsi0 local-lvm:vm-1000-disk-0,ssd=1
qm disk resize 1000 scsi0 30G
qm set 1000 --boot c --bootdisk scsi0

qm template 1000


echo "Creating the worker template for the 02 Proxmox node..."
qm create 2000  --name k3s-worker-node-medium \
  --core 8 --cpu cputype=host \
  --memory 8192 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit

sleep 5
cd /mnt/pve/cephfs/template/iso

qm importdisk 2000 ubuntu-24.10-minimal-cloudimg-amd64.img local-lvm
qm set 2000 --scsihw virtio-scsi-pci --scsi0 local-lvm:vm-2000-disk-0,ssd=1
qm disk resize 2000 scsi0 30G
qm set 2000 --boot c --bootdisk scsi0

qm template 2000


echo "Creating the worker template for the 03 Proxmox node..."
qm create 3000  --name k3s-worker-node-medium \
  --core 8 --cpu cputype=host \
  --memory 8192 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit

sleep 5
cd /mnt/pve/cephfs/template/iso

qm importdisk 3000 ubuntu-24.10-minimal-cloudimg-amd64.img local-lvm
qm set 3000 --scsihw virtio-scsi-pci --scsi0 local-lvm:vm-3000-disk-0,ssd=1
qm disk resize 3000 scsi0 30G
qm set 3000 --boot c --bootdisk scsi0

qm template 3000

### Wait a few seconds for everything to come online
sleep 30
echo "Moving the Control plane templates out to all Proxmox nodes"
qm migrate 2000 proxmox02
qm migrate 3000 proxmox03


