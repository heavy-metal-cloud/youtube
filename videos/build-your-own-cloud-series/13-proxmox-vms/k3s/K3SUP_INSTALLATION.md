# Install a Downstream Kubernetes cluster using K3sup
This document explains how to install k3s clusters using the k3sup tool.

>(REFERENCE: [https://github.com/alexellis/k3sup](https://github.com/alexellis/k3sup))

### (OPTIONAL) Make sure all VMs have a unique hostname
>(NOTE: This step is only required if your VM's don't have unique names)

SSH into each VM and make sure the hostname is unique before creating the downstream cluster 
```shell
# sudo hostnamectl set-hostname <HOSTNAME>
### For example:
sudo hostnamectl set-hostname k3s-worker-01-02

### Restart the VM for the change to take effect
sudo shutdown -r now
```

## Build a Cluster using k3sup
### Install K3sup (on the Platform server)
I will be running k3sup from the platform server.  To install k3sup, ssh into the platform server and run the following command:

```shell
curl -sLS https://get.k3sup.dev | sh
sudo install k3sup /usr/local/bin/

k3sup --help
```

### Locate your OpenSSH private key
When you were creating your VM's in Proxmox, you should have included a public SSH key in the Cloud-init settings. You will
want to find the private key associated with this public key. This will be required for K3sup to communicate with the VM's and install
k3s remotely.

### Update the bootstrap shell script (on the Platform server)
I will be referring to a `bootstrap.sh` script. That script is located here: [bootstrap.sh](bootstrap.sh)

The first section is the primary control plane. Two additional control planes are then
defined for high availability. The remaining sections are for worker nodes. I'm using k3sup to install
k3s. k3sup essentially will SSH into each VM used for Kubernetes and execute the k3s installation commands.

Update the bootstrap file for your environment. The important sections that you will
have to change are listed below:

```
### This is a snippet of the 'bootstrap.sh' file ###
...
--host 192.168.3.103 \      ### <-- This is the VM IP that you are installing to
--server-host 192.168.3.101 \   ### <-- This is the primary control plane IP defined at the top of the script
--server-user ubuntu \     ### <-- This is the user used to SSH into the VM
--user ubuntu \            
--ssh-key "${MY_SSH_KEY}" \    ### <-- This is an environment var pointing to your SSH private key, associated with the '--server-user'
--tls-san k3s-api-01.heavymetalcloud.lan  ### <-- If you have a load balancer setup for the HA control planes, define the hostname here
...
```

### Run the bootstrap script (from the Platform server)
Run the following commands to set up the Environment variable and then run the `bootstrap.sh` script:

```shell
### Create an environment variable that points to your private SSH key used to authenticate to the Proxmox VMs
export MY_SSH_KEY=~/.ssh/my_private_ssh_key

cd <LOCATION_OF_THE_BOOTSTRAP_SCRIPT>
./bootstrap.sh
```

### Connect to the downstream cluster and verify it is running
You should now have a downstream cluster up and running. The `bootstrap.sh` script should
have created a `kubeconfig` in the `~/downstream-kubeconfig.yaml` directory of your Platform server.

Use this file to connect to the Downstream kubernetes cluster and verify that everything is running.
You can use the following commands:

```shell
kubectl config get-contexts
kubectl config set-context <NAME_OF_YOUR_DOWNSTREAM_CLUSTER_CONTEXT>
kubectl config use-context <NAME_OF_YOUR_DOWNSTREAM_CLUSTER_CONTEXT>

kubectl cluster-info
### You should see information about the cluster

kubectl get nodes
### You should see all the nodes you configured using the 'bootstrap.sh' script

kubectl get pods -A 
### This should show all running pods on the downstream cluster
```




