# ==============================================================================
# TEMPLATES (re-implementation of templates-*.sh)
#
# This file recreates, in Terraform, the Proxmox templates that were previously
# built by the bash scripts in the parent directory:
#   - templates-ceph.sh                -> vm 1000   (ceph worker)
#   - templates-local.sh               -> 1015/1025/1035 (high-speed local workers)
#   - templates-control-plane-local.sh -> 1138/2138/3138 (control-plane)
#
# SINGLE SOURCE OF TRUTH:
#   Every template is described in ONE place: var.templates (terraform.tfvars),
#   the same pattern used for the cluster VMs (var.cluster_nodes). Each entry is
#   self-contained (name, node, vm_id, datastore, sizing, tags, cloud-init), so
#   you add or remove a template by editing that map - never this file. This
#   resource simply renders the map with for_each.
#
#   You manually assign each template's vm_id in the map; cluster_nodes entries
#   reference those ids via template_id. Keep the two in sync.
#
# HOW DISK IMPORT WORKS WITHOUT SSH:
#   The bash scripts use `qm importdisk`, which the provider cannot do directly.
#   Instead, we reference the cloud image that ALREADY lives on the shared
#   datastore (var.image_storage / var.image_name) via disk.file_id. Proxmox
#   imports the image into the VM's datastore on create. Because the image is
#   on the shared 'cephfs' datastore, it is reachable from every node, so this
#   works for the local-lvm templates on proxmox01/02/03 too.
#
#   => Terraform owns the templates. The cluster VMs in vm.tf declare a
#      depends_on on this template resource, so template creation is a HARD
#      ordering dependency before any VM is cloned.
#
# NOTE: building templates reintroduces an SSH requirement only for snippet
#   uploads (the per-VM cloud-init meta-data files in vm.tf). Disk import here
#   uses the API (file_id), not SSH. See README.md -> "Authentication" -> "SSH".
# ==============================================================================

locals {
  # file_id points at the cloud image on the shared datastore. content_type for
  # a *.img / *.qcow2 cloud image on Proxmox is "iso".
  cloud_image_file_id = "${var.image_storage}:iso/${var.image_name}"
}

# ==============================================================================
# One resource renders every entry in var.templates.
# ==============================================================================
resource "proxmox_virtual_environment_vm" "template" {
  for_each = var.templates

  name      = each.value.name
  node_name = each.value.node
  vm_id     = each.value.vm_id
  tags      = each.value.tags
  template  = true

  # The VM must stay powered off so it can be converted to a template.
  started = false

  cpu {
    cores = each.value.cores
    type  = var.cpu_type
  }

  memory {
    dedicated = each.value.memory_mb
    floating  = 0
  }

  # Import the shared cloud image into this template's datastore.
  disk {
    datastore_id = each.value.datastore
    interface    = "scsi0"
    file_id      = local.cloud_image_file_id
    file_format  = var.disk_file_format
    size         = each.value.disk_gb
    ssd          = true
  }

  scsi_hardware = var.scsi_hardware

  # Boot from the imported scsi0 disk (mirrors `qm set --boot c --bootdisk scsi0`).
  boot_order = ["scsi0"]

  initialization {
    datastore_id      = each.value.ci_datastore
    user_data_file_id = each.value.user_data_file_id
    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
    user_account {
      username = var.cloudinit_user
    }
  }

  network_device {
    bridge = var.network_bridge
    model  = var.net_model
  }

  agent {
    enabled = true
  }

  operating_system {
    type = var.os_type
  }

  vga {
    type = "serial0"
  }

  serial_device {}
}
