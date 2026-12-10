# ==============================================================================
# OUTPUTS
# Terraform owns BOTH the templates (templates.tf) and the cluster VMs (vm.tf).
# The cluster VMs declare depends_on on the templates, so template creation is a
# hard ordering dependency before any VM is cloned. The cluster topology itself
# lives in var.cluster_nodes (terraform.tfvars).
# ==============================================================================

output "cluster_vms" {
  description = "Map of deployed cluster VMs keyed by VM id."
  value = {
    for k, vm in proxmox_virtual_environment_vm.cluster_vms :
    k => {
      name         = vm.name
      node_name    = vm.node_name
      vm_id        = vm.vm_id
      storage_type = var.cluster_nodes[k].storage_type
      ipv4_config  = try(vm.initialization[0].ip_config[0].ipv4[0].address, null)
    }
  }
}

output "k3s_topology" {
  description = "The k3s bootstrap plan derived from cluster_nodes, keyed by VM id (only nodes with k3s.enabled = true)."
  value = {
    cluster_name = var.cluster_name
    nodes = {
      for k, n in var.cluster_nodes : k => {
        name   = n.name
        ip     = split("/", n.ip_cidr)[0]
        role   = n.k3s.role
        order  = n.k3s.order
        labels = n.k3s.labels
      } if n.k3s.enabled
    }
  }
}

output "templates" {
  description = "Map of all Proxmox templates, keyed by their var.templates key (from the templates map in terraform.tfvars)."
  value = {
    for k, t in proxmox_virtual_environment_vm.template :
    k => {
      name      = t.name
      node_name = t.node_name
      vm_id     = t.vm_id
    }
  }
}
