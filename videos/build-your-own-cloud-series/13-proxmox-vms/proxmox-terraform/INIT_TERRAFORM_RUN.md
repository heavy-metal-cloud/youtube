# First steps before running Terraform
This Document assumes you will be running from a Unix environment like Ubuntu.
All values are just examples.

## From Proxmox
### API Key and account
token ID: tf-service-acct@pam!secret-proxmox-token
Secret: f900e9a4-ab19-4fde-8f2d-e2461e6c2081

## Settings
### Environment variables
```shell
export PROXMOX_VE_ENDPOINT="https://proxmox01.heavymetalcloud.lan:8006/"
export PROXMOX_VE_API_TOKEN='tf-service-acct@pam!secret-proxmox-token=f900e9a4-ab19-4fde-8f2d-e2461e6c2081'
export PROXMOX_VE_INSECURE="true"

# SSH (needed for snippet uploads + disk import)
export PROXMOX_VE_SSH_USERNAME="root"
export PROXMOX_VE_SSH_PRIVATE_KEY="$(cat ~/.ssh/id_rsa)"

# Used for k3sup
export MY_SSH_KEY=~/.ssh/id_rsa
```

### Make sure your SSH key is trusted on every node
The provider's SSH user is root, so your public key must be in /root/.ssh/authorized_keys on all nodes you touch (proxmox01/02/03 and 192.168.3.4):

```shell
# Test on proxmox01 by running this:
ssh root@192.168.3.4
# You should be able to login without a password
```

## Usage

```bash
cd proxmox-terraform
terraform init
terraform plan
terraform apply -parallelism=3
```
