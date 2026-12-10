# ==============================================================================
# CLUSTER VM DEPLOYMENT
# Replicates k8s-cluster-cp-worker-vms.sh
#
# The node definitions live in ONE place: var.cluster_nodes (set in
# terraform.tfvars). This file only renders them. Delete an entry from that map
# and the VM, its cloud-init snippet, and its k3s join all disappear together.
#
# TEMPLATES ARE MANAGED BY TERRAFORM (templates.tf):
#   The templates referenced by each node's `template_id` (1000, 1015/1025/1035,
#   1138/2138/3138) are created by the template resource in templates.tf.
#   The cluster_vms resource declares depends_on on that template resource, so
#   template creation is a hard ordering dependency before any VM is cloned.
#
# CLOUD-INIT IS PER NODE:
#   Each cluster_nodes entry carries its own cloudinit_datastore_id,
#   cloudinit_user_data_file_id and cloudinit_snippet_storage, so ceph-backed
#   VMs can use the ceph cloud-init location and local-storage VMs the local one.
# ==============================================================================

# ==============================================================================
# Per-VM cloud-init meta-data files
# The bpg/proxmox provider (this version) has no `hostname` attribute on the
# VM resource, so we set the guest hostname via a cloud-init meta-data file
# containing `local-hostname`. Each file is uploaded to the storage that the
# node designates via cloudinit_snippet_storage (must have the 'snippets'
# content type enabled) and referenced by meta_data_file_id below.
#
# NOTE: uploading snippets uses the provider's SSH connection, so SSH must be
# configured (PROXMOX_VE_SSH_USERNAME + key). This is the one remaining SSH
# dependency, required to set unique per-VM hostnames.
# ==============================================================================
resource "proxmox_virtual_environment_file" "cloudinit_metadata" {
  for_each = var.cluster_nodes

  node_name    = each.value.target_node
  datastore_id = each.value.cloudinit_snippet_storage
  content_type = "snippets"

  source_raw {
    file_name = "meta-data-${each.value.name}.yaml"

    # `local-hostname` is what cloud-init uses to write /etc/hostname on boot.
    # `instance-id` must change to force cloud-init to re-apply on re-clone.
    data = <<-EOT
      instance-id: ${each.key}-${each.value.name}
      local-hostname: ${each.value.name}
      hostname: ${each.value.name}
      manage_etc_hosts: true
    EOT
  }
}

# ==============================================================================
# Deploy VMs by cloning the appropriate template
# ==============================================================================
resource "proxmox_virtual_environment_vm" "cluster_vms" {
  for_each = var.cluster_nodes

  name      = each.value.name
  node_name = each.value.target_node
  vm_id     = tonumber(each.key)
  tags      = each.value.tags

  # Cross-node clone: node_name MUST be the node where the template lives.
  clone {
    vm_id     = each.value.template_id
    node_name = each.value.source_node
    full      = true
  }

  network_device {
    bridge = var.network_bridge
    model  = var.net_model
  }

  # Apply network / cloud-init settings on the cloned VM (target node).
  # All cloud-init locations come from the per-node cluster_nodes entry so that
  # ceph vs local storage VMs each use their own cloud-init placement.
  initialization {
    datastore_id      = each.value.cloudinit_datastore_id
    user_data_file_id = each.value.cloudinit_user_data_file_id

    # Sets the guest OS hostname (/etc/hostname) via cloud-init meta-data.
    meta_data_file_id = proxmox_virtual_environment_file.cloudinit_metadata[each.key].id

    ip_config {
      ipv4 {
        address = each.value.ip_cidr
        gateway = var.vm_gateway
      }
    }

    dns {
      servers = [var.vm_nameserver]
    }

    user_account {
      username = var.cloudinit_user
    }
  }

  agent {
    enabled = true
  }

  # HARD DEPENDENCY: templates must exist (and be converted to templates)
  # before any VM can be cloned from them. The clone.vm_id is a plain number,
  # so Terraform cannot infer this edge on its own - declare it explicitly.
  # (The cloudinit_metadata edge is inferred automatically via meta_data_file_id,
  # so it is intentionally not repeated here.)
  depends_on = [
    proxmox_virtual_environment_vm.template,
  ]

  # Power the VM on after creation (mirrors `qm start` / status/start).
  started = true
  on_boot = true
}
