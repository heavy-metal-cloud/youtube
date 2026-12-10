# Provision a k8s cluster nodes using Proxmox
This document outlines how to deploy a medium-sized k8s nodes using Proxmox.

We will be using some scripts to make this easier. For more in-depth details, take a look at the [CLUSTER_DETAILS.md](CLUSTER_DETAILS.md) document
in this directory.

Check out my YouTube Channel for more videos and content!
- [https://www.youtube.com/@HeavyMetalCloud](https://www.youtube.com/@HeavyMetalCloud)

## Dependencies
You should already have a Proxmox cluster running with Ceph for shared storage.  You should also have a basic understanding
of Proxmox and creating Templates/VM's

## Deploy k8s nodes
### Set up the scripts in Proxmox
Shell into one of the Proxmox nodes then run the following commands:

```shell
cd /mnt/pve/cephfs
mkdir k8s-node-scripts
cd k8s-node-scripts

vi templates.sh
```

Now paste the contents of [templates.sh](templates.sh) into the VI editor. Save and close.

```shell

### Perform the same operation for the following files:
vi control-plane-vms.sh
## copy the contents of the file, save and close
vi worker-vms01.sh
## copy the contents of the file, save and close
vi worker-vms02.sh
## copy the contents of the file, save and close
vi worker-vms03.sh
## copy the contents of the file, save and close

chmod +x *.sh
```

The scripts should now be available to all the Proxmox nodes, via the CephFS share.

### Run the scripts for Proxmox01
Open a shell for the Proxmox01 server, then run the following commands:

```shell
### Setup the VM templates for control plane and worker nodes for k8s
/mnt/pve/cephfs/k8s-node-scripts/templates.sh

### Run this script to set up the Control plane VMs
/mnt/pve/cephfs/k8s-node-scripts/control-plane-vms.sh

### Once the first script is finished, run the script to set up worker VMs.
/mnt/pve/cephfs/k8s-node-scripts/worker-vms01.sh
```

>(NOTE: You'll have to start the Control Plane VM's on Proxmox02 and Proxmox03)

### Run the scripts for Proxmox02
Open a shell for the Proxmox02 server, then run the following commands:

```shell
/mnt/pve/cephfs/k8s-node-scripts/worker-vms02.sh
```

### Run the scripts for Proxmox03
Open a shell for the Proxmox03 server, then run the following commands:

```shell
/mnt/pve/cephfs/k8s-node-scripts/worker-vms03.sh
```

At this point you should have six VMs running with two on each node (one control plane and one worker node.)