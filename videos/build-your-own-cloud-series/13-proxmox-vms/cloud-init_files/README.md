# Cloud Init Script info
This folder contains a sample cloud-init script

Check out my YouTube Channel for more videos and content!
- [https://www.youtube.com/@HeavyMetalCloud](https://www.youtube.com/@HeavyMetalCloud)

## Setting up the script
There are two locations where cloud-init scripts reside.

1. On the local volume of each proxmox node
2. (OPTIONAL) On a shared Ceph volume used by all nodes

## SSH keypair
For the cloud init, you'll need an SSH keypair to login to the VM's. This will also be required later when adding
Kubernetes on top of the VM's. To create an SSH key that's compliant with Federal Information Processing Standard (FIPS) Publication 140-2,
run the following command:

>(NOTE: ECDSA is preferred if it's available)

```shell
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa_fips

#-or if your runtime supports it, use this:
ssh-keygen -t ecdsa -b 384 -f ~/.ssh/id_ecdsa_fips
```

## Snippet support Dependencies
To use the cloud init script, snippet support will have to be enabled:

### For local volumes on each node
From the main Web UI screen, select the following from the left-hand window pane:
- `Datacenter` -> `proxmox01` - `Shell`

In the shell, run the following command:
```shell
pvesm set local --content images,rootdir,vztmpl,backup,iso,snippets
```

### For shared Ceph volumes
From the main Web UI screen, select the following from the left-hand window pane:
- `Datacenter` -> `<NODE_NAME>` - `Shell`

In the shell, run the following command:
```shell
pvesm set cephfs --content images,rootdir,vztmpl,backup,iso,snippets
```

## Adding the `cloud-init-user.yaml` file
### For local volumes on each node
From the shell of **EACH** node perform the following steps:

```shell
cd /var/lib/vz/snippets

### (NOTE: You can use any editor here. I'm using VI to create the cloud-init user config file.)
## Paste the contents of your cloud-init-user.yaml file and then save/close the file.
vi cloud-config-user.yaml
```


### (OPTIONAL) For shared Ceph volumes
>(NOTE: This only has to be performed from one node. Since this is a shared volume, all nodes will have access to the file.)

From the shell of one node perform the following steps:

```shell
cd /mnt/pve/cephfs/snippets

### (NOTE: You can use any editor here. I'm using VI to create the cloud-init user config file.)
## Paste the contents of your cloud-init-user.yaml file and then save/close the file.
vi cloud-config-user.yaml
```