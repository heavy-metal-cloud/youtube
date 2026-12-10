# Agents markdown file for building out a medium-sized cluster
>(IMPORTANT!!! THE LLM/AGENT SHOULD NOT MODIFY THIS FILE EVER. This file is intended to give the AGENT instructions.)

## Purpose
This is a Terraform script used to create a Kubernetes cluster running on VM's in Proxmox
with k3s as the Kubernetes distribution. Below are the key files and order is important for example, VM's depend
on templates being in place first and k3s requires that the VMs are running.

>(NOTE: The cluster that this terraform script will create will be called the "downstream cluster")

1. Entrypoint [main.tf](main.tf)
2. Create VM Templates [templates.tf](templates.tf)
3. Once the Templates are created, create the VM's [vm.tf](vm.tf)
4. With the VM's running install k3s using k3sup [k3sup.tf](k3sup.tf)

Additional Terraform Files:
- Terraform Providers [providers.tf](providers.tf)
- Terraform Outputs [outputs.tf](outputs.tf)
- Terraform Variable definitions [variables.tf](variables.tf)
- Custom Variable assignments [terraform.tfvars](terraform.tfvars)

## Guidelines and Spirit of the project
The goal of this project is to be able to build a cluster by modifying the variables in [terraform.tfvars](terraform.tfvars)
without the need to modify any of the *.tf files.  So, all templates and VM's are in a global map defining how
the cluster should be built.

## Environments
I usually run my agents on windows, but check first to be sure. Running agents in Windows tends to create some issues with Agent calls that run in parallel. To prevent
these issues, run your tool calls one at a time.

Also, although the Agent typically runs in windows the Terraform script will run from an Ubuntu server. 

>(IMPORTANT!!! Make sure that carriage returns and line endings are set for an Ubuntu environment to avoid issues.)

## Tasks
These are tasks that you should perform:

- Nothing to change at this time. Just inspect the project and report back.