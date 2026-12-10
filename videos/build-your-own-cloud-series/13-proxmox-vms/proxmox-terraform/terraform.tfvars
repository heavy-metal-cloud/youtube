# ==============================================================================
# Terraform variables.
#
# NOTE: Proxmox credentials are NOT set here. They come from environment
# variables (PROXMOX_VE_ENDPOINT, PROXMOX_VE_API_TOKEN, etc.).
# See README.md -> "Authentication".
#
# The cluster topology lives in ONE place: the cluster_nodes map below. Each
# entry fully describes a VM: where it lands, which template to clone, where its
# cloud-init lives (ceph vs local), its Proxmox tags, and whether/how it joins
# k3s (role + order + labels). Delete an entry and the VM, its cloud-init, and
# its k3s join all disappear together.
# ==============================================================================

# --- REQUIRED (environment-specific) ---
# image_name has NO default - you must set it to a real image that exists on
# image_storage (e.g. an Ubuntu cloud image placed on the shared cephfs).
image_name    = "ubuntu-26.04-minimal-cloudimg-amd64.img"
image_storage = "cephfs"

ceph_storage  = "ceph-pool-01"
local_storage = "local-lvm"

# ==============================================================================
# UNIFIED TEMPLATE MAP (single source of truth for templates.tf)
#
# Each entry fully describes a Proxmox template. Add or remove templates here -
# no Terraform code changes needed. You manually assign each template's vm_id;
# cluster_nodes.template_id (below) must reference those same ids.
#
# Per-template fields (see variables.tf -> templates for the full schema):
#   name              - template name shown in Proxmox
#   node              - Proxmox node the template is built on
#   vm_id             - the Proxmox VM id to use for the template
#   datastore         - datastore the imported disk lives on (scsi0)
#   cores             - CPU cores
#   memory_mb         - memory in MB
#   disk_gb           - disk size in GB
#   tags              - Proxmox labels; use [] for none
#   ci_datastore      - storage for the template's cloud-init drive (ide2)
#   user_data_file_id - cloud-init user-data snippet file id
# ==============================================================================
templates = {
  # Ceph worker template (vm 1000, on proxmox01)
  "worker-ceph" = {
    name              = "k3s-worker-node-medium"
    node              = "proxmox01"
    vm_id             = 1000
    datastore         = "ceph-pool-01"
    cores             = 8
    memory_mb         = 8192
    disk_gb           = 30
    tags              = ["k8s-template", "k8s-worker", "ceph-storage"]
    ci_datastore      = "ceph-pool-01"
    user_data_file_id = "cephfs:snippets/cloud-config-user.yaml"
  }

  # High-speed local worker templates (one per node): 1015 / 1025 / 1035
  "worker-hs-proxmox01" = {
    name              = "k3s-worker-hs-proxmox01-medium"
    node              = "proxmox01"
    vm_id             = 1015
    datastore         = "local-lvm"
    cores             = 6
    memory_mb         = 16384
    disk_gb           = 50
    tags              = ["k8s-template", "k8s-worker", "local-storage"]
    ci_datastore      = "local-lvm"
    user_data_file_id = "local:snippets/cloud-config-user.yaml"
  }
  "worker-hs-proxmox02" = {
    name              = "k3s-worker-hs-proxmox02-medium"
    node              = "proxmox02"
    vm_id             = 1025
    datastore         = "local-lvm"
    cores             = 6
    memory_mb         = 16384
    disk_gb           = 50
    tags              = ["k8s-template", "k8s-worker", "local-storage"]
    ci_datastore      = "local-lvm"
    user_data_file_id = "local:snippets/cloud-config-user.yaml"
  }
  "worker-hs-proxmox03" = {
    name              = "k3s-worker-hs-proxmox03-medium"
    node              = "proxmox03"
    vm_id             = 1035
    datastore         = "local-lvm"
    cores             = 6
    memory_mb         = 16384
    disk_gb           = 50
    tags              = ["k8s-template", "k8s-worker", "local-storage"]
    ci_datastore      = "local-lvm"
    user_data_file_id = "local:snippets/cloud-config-user.yaml"
  }

  # Control-plane local templates (one per node): 1138 / 2138 / 3138
  "cp-proxmox01" = {
    name              = "k3s-cp-hs-proxmox01-medium"
    node              = "proxmox01"
    vm_id             = 1138
    datastore         = "local-lvm"
    cores             = 2
    memory_mb         = 4096
    disk_gb           = 15
    tags              = ["k8s-template", "k8s-control-plane", "local-storage"]
    ci_datastore      = "local-lvm"
    user_data_file_id = "local:snippets/cloud-config-user.yaml"
  }
  "cp-proxmox02" = {
    name              = "k3s-cp-hs-proxmox02-medium"
    node              = "proxmox02"
    vm_id             = 2138
    datastore         = "local-lvm"
    cores             = 2
    memory_mb         = 4096
    disk_gb           = 15
    tags              = ["k8s-template", "k8s-control-plane", "local-storage"]
    ci_datastore      = "local-lvm"
    user_data_file_id = "local:snippets/cloud-config-user.yaml"
  }
  "cp-proxmox03" = {
    name              = "k3s-cp-hs-proxmox03-medium"
    node              = "proxmox03"
    vm_id             = 3138
    datastore         = "local-lvm"
    cores             = 2
    memory_mb         = 4096
    disk_gb           = 15
    tags              = ["k8s-template", "k8s-control-plane", "local-storage"]
    ci_datastore      = "local-lvm"
    user_data_file_id = "local:snippets/cloud-config-user.yaml"
  }
}

# --- NETWORK defaults (shared by all cluster VMs) ---
network_bridge = "vmbr0"
vm_gateway     = "192.168.3.1"
vm_nameserver  = "192.168.3.2"

# SSH Key used by k3sup to setup the k8s nodes. This should point to the private key on the machine running Terraform.
# It's assumed that the associated public key will be on the VM hosting k3s. This should have been added in the cloud-init
# script used to create each VM.
k3sup_ssh_key = "~/.ssh/id_rsa_fips"

# Name of the downstream k3s cluster. Without this the cluster comes online as
# "default"; this value names the kubeconfig context/cluster and the k3s CA.
cluster_name = "k8s-medium-cluster-01"

# Extra k3s server arguments applied to every control-plane node (primary
# install + server joins) via --k3s-extra-args. Uncomment to customize the
# server stack (disable components, add taints, etc.) without editing k3sup.tf.
# k3sup_server_extra_args = "--disable traefik --disable servicelb --node-taint key=value:NoExecute"

# --- RARELY CHANGED (only override if you know why) ---
# cloudinit_user = "ubuntu"
# cpu_type       = "host"
# net_model      = "virtio"
# os_type        = "l26"
# scsi_hardware  = "virtio-scsi-pci"
# disk_file_format = "raw"

# ==============================================================================
# UNIFIED CLUSTER NODE MAP
#
# Per-node fields (see variables.tf -> cluster_nodes for the full schema):
#   name / target_node / source_node / template_id / ip_cidr / storage_type
#   cloudinit_datastore_id       - cloud-init drive (ide2) datastore
#   cloudinit_user_data_file_id  - user-data snippet file id
#   cloudinit_snippet_storage    - where the per-VM meta-data snippet is uploaded
#   tags                         - Proxmox labels; use [] for none
#   k3s = { enabled, role, order, labels }
#     role   : "primary_server" | "server" | "worker" | "high_speed_worker"
#     order  : bootstrap order (lower first); give the primary the lowest
#     labels : k8s node labels, e.g. { node-type = "high-speed" }
#
# Ceph-backed VMs point their cloud-init at the shared ceph storage (ceph-pool-01
# drive + cephfs snippets); local-storage VMs point theirs at the local storage
# (local-lvm drive + 'local' snippets). The snippet storage must have the
# 'snippets' content type enabled and be reachable by the target node.
# ==============================================================================
cluster_nodes = {
  # ---- Control Plane Nodes ----
  "1501" = {
    name         = "k3s-cp-hs-01"
    target_node  = "proxmox01"
    source_node  = "proxmox01"
    template_id  = 1138
    ip_cidr      = "192.168.3.101/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-control-plane", "local-storage"]

    k3s = {
      enabled = true
      role    = "primary_server"
      order   = 1
      labels  = {}
    }
  }
  "1502" = {
    name         = "k3s-cp-hs-02"
    target_node  = "proxmox02"
    source_node  = "proxmox02"
    template_id  = 2138
    ip_cidr      = "192.168.3.102/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-control-plane", "local-storage"]

    k3s = {
      enabled = true
      role    = "server"
      order   = 2
      labels  = {}
    }
  }
  "1503" = {
    name         = "k3s-cp-hs-03"
    target_node  = "proxmox03"
    source_node  = "proxmox03"
    template_id  = 3138
    ip_cidr      = "192.168.3.103/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-control-plane", "local-storage"]

    k3s = {
      enabled = true
      role    = "server"
      order   = 3
      labels  = {}
    }
  }

  # ---- Worker Nodes (High Speed Local) ----
  "115" = {
    name         = "k3s-worker-hs-01-05"
    target_node  = "proxmox01"
    source_node  = "proxmox01"
    template_id  = 1015
    ip_cidr      = "192.168.3.115/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-worker", "local-storage"]

    k3s = {
      enabled = true
      role    = "high_speed_worker"
      order   = 20
      labels  = { node-type = "high-speed" }
    }
  }
  "116" = {
    name         = "k3s-worker-hs-01-06"
    target_node  = "proxmox01"
    source_node  = "proxmox01"
    template_id  = 1015
    ip_cidr      = "192.168.3.116/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-worker", "local-storage"]

    k3s = {
      enabled = true
      role    = "high_speed_worker"
      order   = 21
      labels  = { node-type = "high-speed" }
    }
  }
  "215" = {
    name         = "k3s-worker-hs-02-05"
    target_node  = "proxmox02"
    source_node  = "proxmox02"
    template_id  = 1025
    ip_cidr      = "192.168.3.125/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-worker", "local-storage"]

    k3s = {
      enabled = true
      role    = "high_speed_worker"
      order   = 22
      labels  = { node-type = "high-speed" }
    }
  }
  "216" = {
    name         = "k3s-worker-hs-02-06"
    target_node  = "proxmox02"
    source_node  = "proxmox02"
    template_id  = 1025
    ip_cidr      = "192.168.3.126/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-worker", "local-storage"]

    k3s = {
      enabled = true
      role    = "high_speed_worker"
      order   = 23
      labels  = { node-type = "high-speed" }
    }
  }
  "315" = {
    name         = "k3s-worker-hs-03-05"
    target_node  = "proxmox03"
    source_node  = "proxmox03"
    template_id  = 1035
    ip_cidr      = "192.168.3.135/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-worker", "local-storage"]

    k3s = {
      enabled = true
      role    = "high_speed_worker"
      order   = 24
      labels  = { node-type = "high-speed" }
    }
  }
  "316" = {
    name         = "k3s-worker-hs-03-06"
    target_node  = "proxmox03"
    source_node  = "proxmox03"
    template_id  = 1035
    ip_cidr      = "192.168.3.136/24"
    storage_type = "local"

    cloudinit_datastore_id      = "local-lvm"
    cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
    cloudinit_snippet_storage   = "local"

    tags = ["k8s-worker", "local-storage"]

    k3s = {
      enabled = true
      role    = "high_speed_worker"
      order   = 25
      labels  = { node-type = "high-speed" }
    }
  }
}
