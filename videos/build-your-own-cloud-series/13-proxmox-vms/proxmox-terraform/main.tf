# ==============================================================================
# main.tf
#
# This file is intentionally (almost) empty. The cluster configuration that used
# to live here has been reorganized:
#
#   - The cluster node definitions (the old `local.cluster_nodes` map) now live
#     in ONE place: var.cluster_nodes, defined in terraform.tfvars. That single
#     map drives VM creation, cloud-init placement, tags, and the k3s bootstrap.
#
#   - The VM resources (per-VM cloud-init meta-data + the clone/VM resource)
#     moved to vm.tf.
#
#   - The k3s bootstrap (k3sup) moved to k3sup.tf and now derives its ordered
#     server/worker lists from var.cluster_nodes.
#
#   - Proxmox templates are built in templates.tf.
#
# Provider config: providers.tf. Inputs: variables.tf. Outputs: outputs.tf.
# ==============================================================================
