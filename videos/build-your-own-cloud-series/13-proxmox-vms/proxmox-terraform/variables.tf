# ==============================================================================
# VARIABLES
#
# This file is organized so a new team member can quickly see what to change:
#
#   1. REQUIRED (environment-specific)  -> edit these for your cluster
#   1b. UNIFIED CLUSTER NODE MAP         -> the single source of truth (cluster_nodes)
#   1c. UNIFIED TEMPLATE MAP             -> the single source of truth (templates)
#   3. NETWORK defaults                  -> gateway / DNS / subnet
#   4. RARELY CHANGED                    -> hardware model / OS type / etc.
#   6. K3S / K3SUP                       -> step 3 bootstrap (see k3sup.tf)
#
# NOTE: cluster-VM cloud-init placement (drive datastore, user-data file, snippet
# storage) is set PER NODE inside cluster_nodes so ceph-backed and local-storage
# VMs can each point at their own location. The Proxmox TEMPLATES are likewise
# fully described per-entry inside the `templates` map (section 1c): each entry
# carries its own name, node, vm_id, datastore, sizing, tags, and cloud-init
# location. Add or remove a template by editing that map in terraform.tfvars.
#
# NOTE: Proxmox connection + credentials (endpoint, API token / username /
# password, insecure, ssh username) are intentionally NOT defined as variables.
# They are read from PROXMOX_VE_* environment variables by the provider.
# See README.md -> "Authentication".
# ==============================================================================

# ==============================================================================
# 1. REQUIRED (environment-specific) - edit these for your cluster
# ==============================================================================
variable "image_name" {
  description = "Filename of the source cloud image that already lives on the shared datastore (image_storage). Must be a .img or .qcow2 disk image."
  type        = string

  validation {
    condition     = can(regex("\\.(img|qcow2)$", var.image_name))
    error_message = "image_name must be a .img or .qcow2 disk image (e.g. ubuntu-24.04-minimal-cloudimg-amd64.img)."
  }
}

variable "image_storage" {
  description = "Proxmox storage id (with the 'iso' content type) that exposes the source cloud image, used to build the disk file_id for template imports. Must be reachable from every node (e.g. the shared 'cephfs')."
  type        = string
  default     = "cephfs"
}

variable "ceph_storage" {
  description = "Name of the Ceph storage pool used by ceph-based templates/VMs."
  type        = string
  default     = "ceph-pool-01"
}

variable "local_storage" {
  description = "Name of the local LVM storage used by high-speed templates/VMs."
  type        = string
  default     = "local-lvm"
}

# ==============================================================================
# 1b. UNIFIED CLUSTER NODE MAP (single source of truth)
#
# This ONE map drives everything: which VMs get cloned, where their cloud-init
# lives (ceph vs local), what Proxmox tags they carry, and whether/how they
# join the k3s cluster (and in what order). Delete an entry here and the VM,
# its cloud-init snippet, and its k3s join all disappear together.
#
# Per-node fields:
#   name        - VM name / guest hostname
#   target_node - Proxmox node the VM lands on
#   source_node - node the template lives on (cross-node clone source)
#   template_id - template to clone (must match a vm_id in the templates map)
#   ip_cidr     - static IPv4 in CIDR form, e.g. "192.168.3.101/24"
#   storage_type- "ceph" | "local"  (informational grouping; cloud-init is set
#                 explicitly below so you can mix freely)
#   cloudinit_datastore_id      - storage for the cloud-init drive (ide2)
#   cloudinit_user_data_file_id - user-data snippet file id, e.g.
#                                 "cephfs:snippets/cloud-config-user.yaml"
#   cloudinit_snippet_storage   - storage the per-VM meta-data snippet is
#                                 uploaded to (needs 'snippets' content type)
#   tags        - Proxmox color-coded labels; use [] for none
#   k3s = {
#     enabled   - false => VM is created but never joins k3s
#     role      - "primary_server" | "server" | "worker" | "high_speed_worker"
#     order     - integer bootstrap order (lower runs first); the primary
#                 server should have the lowest order
#     labels    - k8s node labels applied on join, e.g. { node-type = "high-speed" }
#   }
# ==============================================================================
variable "cluster_nodes" {
  description = "Unified map of every cluster VM keyed by VM id (string). Drives VM creation, cloud-init placement, tags, and k3s bootstrap."
  type = map(object({
    name         = string
    target_node  = string
    source_node  = string
    template_id  = number
    ip_cidr      = string
    storage_type = string

    cloudinit_datastore_id      = string
    cloudinit_user_data_file_id = string
    cloudinit_snippet_storage   = string

    tags = list(string)

    k3s = object({
      enabled = bool
      role    = string
      order   = number
      labels  = map(string)
    })
  }))

  validation {
    condition     = alltrue([for _, n in var.cluster_nodes : contains(["ceph", "local"], n.storage_type)])
    error_message = "Each cluster node's storage_type must be either \"ceph\" or \"local\"."
  }

  validation {
    condition     = alltrue([for _, n in var.cluster_nodes : contains(["primary_server", "server", "worker", "high_speed_worker"], n.k3s.role)])
    error_message = "Each cluster node's k3s.role must be one of: \"primary_server\", \"server\", \"worker\", \"high_speed_worker\"."
  }

  validation {
    condition     = length([for _, n in var.cluster_nodes : n if n.k3s.enabled && n.k3s.role == "primary_server"]) <= 1
    error_message = "At most one cluster node may have k3s.role = \"primary_server\"."
  }
}

# ==============================================================================
# 1c. UNIFIED TEMPLATE MAP (single source of truth for templates.tf)
#
# This ONE map drives every Proxmox template that templates.tf builds. Each
# entry is fully self-contained: name, node, vm_id, datastore, sizing, tags,
# and its own cloud-init location. Add or remove a template by editing this map
# in terraform.tfvars - no Terraform code changes needed.
#
# You manually pick each template's vm_id; cluster_nodes.template_id references
# those same ids. Keep them in sync (the value here must match the template_id
# used by any cluster_nodes entry that clones it).
#
# Per-template fields:
#   name             - template name shown in Proxmox
#   node             - Proxmox node the template is built on
#   vm_id            - the Proxmox VM id to use for the template
#   datastore        - datastore the imported disk lives on (scsi0)
#   cores            - CPU cores
#   memory_mb        - memory in MB
#   disk_gb          - disk size in GB
#   tags             - Proxmox color-coded labels; use [] for none
#   ci_datastore     - storage for the template's cloud-init drive (ide2)
#   user_data_file_id- cloud-init user-data snippet file id, e.g.
#                      "cephfs:snippets/cloud-config-user.yaml"
# ==============================================================================
variable "templates" {
  description = "Unified map of every Proxmox template, keyed by a stable identifier. Drives template creation in templates.tf. Each entry is self-contained (placement, sizing, tags, cloud-init)."
  type = map(object({
    name              = string
    node              = string
    vm_id             = number
    datastore         = string
    cores             = number
    memory_mb         = number
    disk_gb           = number
    tags              = list(string)
    ci_datastore      = string
    user_data_file_id = string
  }))

  validation {
    condition     = alltrue([for _, t in var.templates : t.cores >= 1])
    error_message = "Each template's cores must be at least 1."
  }

  validation {
    condition     = alltrue([for _, t in var.templates : t.memory_mb >= 512])
    error_message = "Each template's memory_mb must be at least 512 MB."
  }

  validation {
    condition     = alltrue([for _, t in var.templates : t.disk_gb >= 1])
    error_message = "Each template's disk_gb must be at least 1 GB."
  }

  validation {
    # vm_id must be unique across templates (Proxmox ids are cluster-unique).
    condition     = length([for _, t in var.templates : t.vm_id]) == length(distinct([for _, t in var.templates : t.vm_id]))
    error_message = "Each template must have a unique vm_id."
  }
}

# ==============================================================================
# 3. NETWORK defaults (shared by all cluster VMs)
# ==============================================================================
variable "network_bridge" {
  description = "Linux network bridge attached to each VM."
  type        = string
  default     = "vmbr0"
}

variable "vm_gateway" {
  description = "Default IPv4 gateway applied to every cluster VM."
  type        = string
  default     = "192.168.3.1"
}

variable "vm_nameserver" {
  description = "Default DNS nameserver applied to every cluster VM."
  type        = string
  default     = "192.168.3.2"
}

# ==============================================================================
# 4. RARELY CHANGED (hardware model / OS type / cloud-init user)
# ==============================================================================
variable "cloudinit_user" {
  description = "Default cloud-init username."
  type        = string
  default     = "ubuntu"
}

variable "cpu_type" {
  description = "Emulated CPU type for templates (e.g. 'host' for host passthrough)."
  type        = string
  default     = "host"
}

variable "net_model" {
  description = "NIC model for VMs."
  type        = string
  default     = "virtio"
}

variable "os_type" {
  description = "Proxmox guest OS type identifier (e.g. 'l26' for Linux 2.6+)."
  type        = string
  default     = "l26"
}

variable "scsi_hardware" {
  description = "SCSI controller hardware for templates (e.g. 'virtio-scsi-pci')."
  type        = string
  default     = "virtio-scsi-pci"
}

variable "disk_file_format" {
  description = "Disk image format used when importing the cloud image into a template."
  type        = string
  default     = "raw"
}

# ==============================================================================
# 6. K3S / K3SUP (step 3 - see k3sup.tf)
#
# These drive the k3sup bootstrap that runs AFTER the VMs are created. k3sup
# must be installed on the machine running Terraform, and the SSH key below
# must be able to log in as var.cloudinit_user to every cluster VM.
# ==============================================================================
variable "k3sup_ssh_key" {
  description = "Path to the SSH private key k3sup uses to reach the cluster VMs (e.g. ~/.ssh/id_rsa). Equivalent to the MY_SSH_KEY env var in the original script."
  type        = string
  default     = "~/.ssh/id_rsa"
}

variable "k3sup_tls_san" {
  description = "Additional TLS SAN (API server name) baked into the k3s server certificates, e.g. k3s-api-01.heavymetalcloud.lan."
  type        = string
  default     = "k3s-api-01.heavymetalcloud.lan"
}

variable "k3sup_local_kubeconfig_path" {
  description = "Local path where k3sup writes the kubeconfig downloaded from the primary server."
  type        = string
  default     = "~/downstream-kubeconfig.yaml"
}

variable "k3sup_step_sleep_seconds" {
  description = "Seconds to sleep after each k3sup step, giving the previous node time to come up before the next join."
  type        = number
  default     = 10

  validation {
    condition     = var.k3sup_step_sleep_seconds >= 0
    error_message = "k3sup_step_sleep_seconds must be >= 0."
  }
}

variable "k3sup_reapply_token" {
  description = "Change this value (e.g. to a timestamp) to force all k3sup steps to re-run. k3sup is NOT idempotent, so only do this against freshly created VMs. Leave as the default for normal runs."
  type        = string
  default     = ""
}
# Extra k3s server arguments applied to EVERY control-plane node (the primary
# `k3sup install` and every `k3sup join --server`) via --k3s-extra-args. Set
# this in terraform.tfvars to customize the server stack without editing k3sup.tf.
variable "k3sup_server_extra_args" {
  description = "Extra k3s server arguments passed to k3sup for every control-plane node (primary install and server joins), applied via --k3s-extra-args."
  type        = string
  default     = "--disable traefik --disable servicelb --node-taint key=value:NoExecute"
}

# The k3s cluster name. Without this the cluster shows up as "default" (the
# kubeconfig context, cluster entry, and CA are named after it). Set this in
# terraform.tfvars to give the downstream cluster its own identity, e.g.
# "k8s-medium-cluster-01".
variable "cluster_name" {
  description = "Name of the downstream k3s cluster. Passed to k3sup via --cluster so the kubeconfig context/cluster and the k3s CA are named after it instead of the k3s default of \"default\"."
  type        = string
  default     = "k8s-medium-cluster-01"

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.cluster_name))
    error_message = "cluster_name must be a DNS-1123 label: lowercase alphanumeric characters or '-', starting and ending with an alphanumeric character."
  }
}
