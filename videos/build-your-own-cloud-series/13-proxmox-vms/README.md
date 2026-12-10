# Provision a k8s cluster nodes using Proxmox - Using Ceph
This document outlines how to deploy a medium-sized k8s nodes using Proxmox and Ceph for VM storage.

Check out my YouTube Channel for more videos and content!
- [https://www.youtube.com/@HeavyMetalCloud](https://www.youtube.com/@HeavyMetalCloud)
- 
## Dependencies
You should already have a Proxmox cluster running with Ceph for shared storage.  You should also have a basic understanding
of Proxmox and creating Templates/VM's

### SSH key
For the cloud init, you'll need an SSH keypair to login to the VM's. This will also be required later when adding 
Kubernetes on top of the VM's. To create an SSH key that's compliant with Federal Information Processing Standard (FIPS) Publication 140-2,
run the following command:

>(NOTE: ECDSA is preferred if it's available)

```shell
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa_fips

#-or if your runtime supports it, use this:
ssh-keygen -t ecdsa -b 384 -f ~/.ssh/id_ecdsa_fips
```

Once your keypair is created, you can add the `public` key to your Cloud init script (cloud-init-user.yaml) in the `ssh_authorized_keys:` section.

The `cloud-init-user.yaml` lives in two locations:
- (Ceph Install - Once for all nodes) - `/mnt/pve/cephfs/snippets/cloud-config-user.yaml`
- (Local Install - Each node needs this) - `/var/lib/vz/snippets/cloud-config-user.yaml`

## Deploy k8s nodes
### Set up the scripts in Proxmox
Shell into one of the Proxmox nodes then run the following commands:

```shell
cd /mnt/pve/cephfs
mkdir k8s-node-scripts
cd k8s-node-scripts
```

Now paste the contents of [vm-scripts/templates.sh](vm-scripts/templates.sh) into the VI editor. Save and close.

```shell
cd /mnt/pve/cephfs/k8s-node-scripts
## copy the contents of each file then save and close
vi templates-local.sh
vi templates-control-plane-local.sh
vi k8s-cluster-cp-worker-vms.sh

## Cleanup script to remove all VM's and templates
vi cleanup.sh

chmod +x *.sh
```

The scripts should now be available to all the Proxmox nodes, via the CephFS share.

### Run the scripts on Proxmox01
Open a shell for the Proxmox01 server, then run the following commands:

```shell
### Setup the VM templates for control plane and worker nodes for k8s
/mnt/pve/cephfs/k8s-node-scripts/templates-local.sh
/mnt/pve/cephfs/k8s-node-scripts/templates-control-plane-local.sh
/mnt/pve/cephfs/k8s-node-scripts/k8s-cluster-cp-worker-vms.sh
```

At this point you should have six VMs running with two on each node (one control plane and one worker node.)