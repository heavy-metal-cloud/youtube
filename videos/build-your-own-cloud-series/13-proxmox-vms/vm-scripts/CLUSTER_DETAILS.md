# Create a Medium k3s High Availability (HA) cluster using Proxmox
This document creates templates and VM's for a medium-sized cluster of k3s servers.  

## Dependencies
You should already have a Proxmox cluster running with Ceph for shared storage.  You should also have a basic understanding 
of Proxmox and creating Templates/VM's

## Create control planes
### Create the Control-plane template
```shell
qm create 1138  --name k3s-control-plane-medium \
  --core 2 --cpu cputype=host \
  --memory 4096 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit 

cd /mnt/pve/cephfs/template/iso

qm importdisk 1138 ubuntu-24.10-minimal-cloudimg-amd64.img ceph-pool-01
qm set 1138 --scsihw virtio-scsi-pci --scsi0 ceph-pool-01:vm-1138-disk-0,ssd=1
qm disk resize 1138 scsi0 20G
qm set 1138 --boot c --bootdisk scsi0

qm template 1138
```

### Set up the Control-plane VM's
We'll use three VM's for a HA Cluster. 
>(NOTE: I'm skipping High availability from a Proxmox perspective (against the VM) since k8s will provide its own failover)

```shell
qm clone 1138 200 --name k3s-cp-01 --full true --target proxmox01
qm set 200 --ipconfig0 ip=192.168.3.100/24,gw=192.168.3.1
qm set 200 --nameserver 192.168.3.2
qm start 200

qm clone 1138 201 --name k3s-cp-02 --full true --target proxmox02
qm set 201 --ipconfig0 ip=192.168.3.101/24,gw=192.168.3.1
qm set 201 --nameserver 192.168.3.2
qm start 201

qm clone 1138 202 --name k3s-cp-01 --full true --target proxmox03
qm set 202 --ipconfig0 ip=192.168.3.102/24,gw=192.168.3.1
qm set 202 --nameserver 192.168.3.2
qm start 202
```

## Create Worker Nodes
>(NOTE: We will be placing the worker node VM's on the primary drive instead of Ceph. This since I have much more storage on the
> boot drive.)
### Create the worker node template (Node 1)
>(IMPORTANT!! You will need one per node!!! This is because we aren't using shared storage!)
```shell
### Run these commands from proxmox01
qm create 2000  --name k3s-worker-node-medium \
  --core 8 --cpu cputype=host \
  --memory 8192 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit 

cd /mnt/pve/cephfs/template/iso

qm importdisk 2000 ubuntu-24.10-minimal-cloudimg-amd64.img local-lvm
qm set 2000 --scsihw virtio-scsi-pci --scsi0 local-lvm:vm-2000-disk-0,ssd=1
qm disk resize 2000 scsi0 30G
qm set 2000 --boot c --bootdisk scsi0

qm template 2000
```

Next, let's create the VM's
>(NOTE: I'm skipping High availability from a Proxmox perspective (against the VM) since k8s will provide its own failover)

>(IMPORTANT!!! Since the worker nodes will be using local disk, you will have to clone each VM from)

```shell
### Run these commands from proxmox01
qm clone 2000 210 --name k3s-worker-01 --full true
qm set 210 --ipconfig0 ip=192.168.3.110/24,gw=192.168.3.1
qm set 210 --nameserver 192.168.3.2
qm start 210
```

### Create the worker node template (Node 2)
>(IMPORTANT!! You will need one per node!!! This is because we aren't using shared storage!)
```shell
### Run these commands from proxmox01
qm create 2001  --name k3s-worker-node-medium \
  --core 8 --cpu cputype=host \
  --memory 8192 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit 

cd /mnt/pve/cephfs/template/iso

qm importdisk 2001 ubuntu-24.10-minimal-cloudimg-amd64.img local-lvm
qm set 2001 --scsihw virtio-scsi-pci --scsi0 local-lvm:vm-2001-disk-0,ssd=1
qm disk resize 2001 scsi0 30G
qm set 2001 --boot c --bootdisk scsi0

qm template 2001
```

Next, let's create the VM's
```shell
### Run these commands from proxmox01
qm clone 2001 211 --name k3s-worker-01 --full true 
qm set 211 --ipconfig0 ip=192.168.3.111/24,gw=192.168.3.1
qm set 211 --nameserver 192.168.3.2
qm start 211
```

### Create the worker node template (Node 3)
>(IMPORTANT!! You will need one per node!!! This is because we aren't using shared storage!)
```shell
### Run these commands from proxmox01
qm create 2003  --name k3s-worker-node-medium \
  --core 8 --cpu cputype=host \
  --memory 8192 --balloon 0 \
  --ciuser ubuntu --ipconfig0 ip=dhcp \
  --cicustom "user=cephfs:snippets/cloud-config-user.yaml" \
  --agent enabled=1 \
  --net0 virtio,bridge=vmbr0 \
  --serial0 socket --vga serial0 \
  --ide2 ceph-pool-01:cloudinit 

cd /mnt/pve/cephfs/template/iso

qm importdisk 2002 ubuntu-24.10-minimal-cloudimg-amd64.img local-lvm
qm set 2002 --scsihw virtio-scsi-pci --scsi0 local-lvm:vm-2002-disk-0,ssd=1
qm disk resize 2002 scsi0 30G
qm set 2002 --boot c --bootdisk scsi0

qm template 2002
```

Next, let's create the VM's
```shell
### Run these commands from proxmox01
qm clone 2002 212 --name k3s-worker-01 --full true --target proxmox01
qm set 212 --ipconfig0 ip=192.168.3.112/24,gw=192.168.3.1
qm set 212 --nameserver 192.168.3.2
qm start 212
```

