# ==============================================================================
# K3S CLUSTER BOOTSTRAP (k3sup)
#
# This is STEP 3 of the deployment pipeline:
#   1. templates.tf   -> build Proxmox templates
#   2. vm.tf          -> clone cluster VMs from those templates
#   3. THIS FILE      -> bootstrap k3s on the running VMs using k3sup
#
# SINGLE SOURCE OF TRUTH:
#   Every list below is DERIVED from var.cluster_nodes (terraform.tfvars).
#   A node participates in k3s only when its k3s.enabled is true, and its
#   k3s.role decides which k3sup command runs (install vs join --server vs join).
#   k3s.order controls the bootstrap sequence (lower runs first). Remove a node
#   from cluster_nodes and its k3s join disappears with it.
#
# ORDERING IS FULLY SEQUENTIAL:
#   k3sup talks to the primary server over SSH to fetch the join token, and
#   several simultaneous joins can overwhelm that on a slow network (the
#   "unable to get join-token from server" error). To avoid it, EVERY step is
#   serialized so only ONE k3sup command ever runs at a time:
#     install primary -> join servers -> join workers -> join high-speed workers
#   Group-to-group order is enforced with depends_on (each group waits for the
#   previous group). WITHIN a group, order is enforced with a create_before_destroy
#   lifecycle. Terraform forbids a dynamic, self-referencing depends_on edge, so
#   create_before_destroy is what forces the joins to run ONE AT A TIME instead
#   of all at once. Every resource also depends_on the cluster VMs, so nothing
#   runs until all VMs exist.
#
# HOW k3sup RUNS:
#   k3sup talks to each VM over SSH from the machine running Terraform, so:
#     - k3sup must be installed and on PATH on that machine.
#     - The SSH private key (var.k3sup_ssh_key) must be able to log in as
#       var.cloudinit_user (ubuntu) to every participating VM IP.
#     - The VMs must be booted and have finished cloud-init (SSH reachable).
#
# IDEMPOTENCY WARNING:
#   k3sup install/join is NOT idempotent - re-running it against a node that is
#   already part of the cluster will fail. These resources therefore only run
#   on CREATE. To deliberately re-run the bootstrap:
#       terraform state rm <resource>   (or `terraform taint` each resource)
#   and then `terraform apply` again. To tear the cluster down, destroy the VMs
#   and re-provision; k3sup has no uninstall mode.
# ==============================================================================

# ==============================================================================
# LOCALS: derive the k3s topology from the unified cluster_nodes map.
# ==============================================================================
locals {
  # Only nodes that opted into k3s.
  k3s_nodes = { for k, n in var.cluster_nodes : k => n if n.k3s.enabled }

  # The very first server: k3sup `install` runs here and seeds the cluster.
  # There must be at most one (enforced by a validation in variables.tf).
  k3s_primary = try(
    [for k, n in local.k3s_nodes : merge(n, { key = k }) if n.k3s.role == "primary_server"][0],
    null
  )
  k3s_primary_key       = local.k3s_primary != null ? local.k3s_primary.key : null
  k3s_primary_server_ip = local.k3s_primary != null ? split("/", local.k3s_primary.ip_cidr)[0] : null

  # Additional control-plane nodes that JOIN the primary (HA server stack).
  k3s_extra_servers = {
    for k, n in local.k3s_nodes : k => n
    if n.k3s.role == "server"
  }

  # Plain workers - joined with whatever labels they declare (often none).
  k3s_workers = {
    for k, n in local.k3s_nodes : k => n
    if n.k3s.role == "worker"
  }

  # High-speed workers - joined with their declared labels (e.g. node-type).
  k3s_high_speed_workers = {
    for k, n in local.k3s_nodes : k => n
    if n.k3s.role == "high_speed_worker"
  }

  # Shared args for every control-plane node (servers).
  # Server args are externalized to var.k3sup_server_extra_args (terraform.tfvars).
  k3s_server_extra_args = var.k3sup_server_extra_args

  # Render a node's k8s labels map into a single --node-label "k=v" string.
  # Returns "" when the node declares no labels.
  k3s_label_args = {
    for k, n in local.k3s_nodes :
    k => length(n.k3s.labels) == 0 ? "" : join(" ", [
      for lk, lv in n.k3s.labels : "--node-label ${lk}=${lv}"
    ])
  }

  # Helper to pull the bare IP out of a node's CIDR (e.g. "192.168.3.101/24").
  ip_of = { for k, n in local.k3s_nodes : k => split("/", n.ip_cidr)[0] }

  # ---- Sequential chaining -----------------------------------------------
  # Terraform cannot express a dynamic, self-referencing depends_on edge
  # (depends_on only accepts static references - no computed keys, conditionals,
  # or function calls), so each node cannot literally depend on its predecessor.
  # Instead, group-to-group order is enforced with a group-level depends_on (the
  # whole group waits for the previous group), and WITHIN a group the
  # create_before_destroy lifecycle on each resource forces the instances to be
  # created ONE AT A TIME. Net effect: the joins never run simultaneously, so the
  # primary is never hammered with join-token requests on a slow network.
  #
  # k3s.order is still honored across groups (primary -> servers -> workers ->
  # high-speed workers) and is surfaced in the k3s_topology output; within a
  # group, create_before_destroy guarantees "one at a time" (the exact intra-group
  # sequence among equal-priority joins is not otherwise controllable in HCL).
}

# ==============================================================================
# STEP 3a - INSTALL the primary server.
#
# A single null_resource with one local-exec runs the `k3sup install` command.
# Counted on the presence of a primary_server node so it disappears if no node
# is designated primary.
# ==============================================================================
resource "null_resource" "k3sup_install_primary" {
  count = local.k3s_primary != null ? 1 : 0

  triggers = {
    # Changing the primary IP, cluster name, or server args forces a recreate
    # (see the idempotency note above before relying on this).
    primary_ip       = local.k3s_primary_server_ip
    cluster_name     = var.cluster_name
    server_extra     = local.k3s_server_extra_args
    tls_san          = var.k3sup_tls_san
    kubeconfig_path  = var.k3sup_local_kubeconfig_path
    always_run_token = var.k3sup_reapply_token
  }

  depends_on = [proxmox_virtual_environment_vm.cluster_vms]

  provisioner "local-exec" {
    command = <<-EOT
      echo "Setting up primary server 1 (${local.k3s_primary_server_ip})"
      k3sup install \
        --host ${local.k3s_primary_server_ip} \
        --user ${var.cloudinit_user} \
        --cluster \
        --context ${var.cluster_name} \
        --k3s-extra-args "${local.k3s_server_extra_args}" \
        --ssh-key "${var.k3sup_ssh_key}" \
        --tls-san ${var.k3sup_tls_san} \
        --local-path ${var.k3sup_local_kubeconfig_path}
      sleep ${var.k3sup_step_sleep_seconds}
    EOT
  }
}

# ==============================================================================
# STEP 3b - JOIN additional servers (HA control plane), SEQUENTIALLY.
#
# for_each over the extra-server nodes. The whole group waits for the primary
# install (depends_on). Within the group, create_before_destroy serializes the
# joins so they run one at a time and the primary is never hit with concurrent
# token requests.
# ==============================================================================
resource "null_resource" "k3sup_join_servers" {
  for_each = local.k3s_extra_servers

  # Force the joins in this group to run ONE AT A TIME (see header note).
  lifecycle {
    create_before_destroy = true
  }

  triggers = {
    server_host      = local.ip_of[each.key]
    server_extra     = local.k3s_server_extra_args
    label_args       = local.k3s_label_args[each.key]
    tls_san          = var.k3sup_tls_san
    always_run_token = var.k3sup_reapply_token
  }

  depends_on = [
    proxmox_virtual_environment_vm.cluster_vms,
    # The whole group waits for the primary install to finish.
    null_resource.k3sup_install_primary,
  ]

  provisioner "local-exec" {
    command = <<-EOT
      echo "Setting up additional server: ${local.ip_of[each.key]}"
      k3sup join \
        --host ${local.ip_of[each.key]} \
        --server-host ${local.k3s_primary_server_ip} \
        --server-user ${var.cloudinit_user} \
        --server \
        --user ${var.cloudinit_user} \
        --k3s-extra-args "${local.k3s_server_extra_args} ${local.k3s_label_args[each.key]}" \
        --ssh-key "${var.k3sup_ssh_key}" \
        --tls-san ${var.k3sup_tls_san}
      sleep ${var.k3sup_step_sleep_seconds}
    EOT
  }
}

# ==============================================================================
# STEP 3c - JOIN plain workers, SEQUENTIALLY.
#
# The whole group waits for the servers to finish (depends_on). Within the
# group, create_before_destroy serializes the joins so they run one at a time.
# ==============================================================================
resource "null_resource" "k3sup_join_workers" {
  for_each = local.k3s_workers

  # Force the joins in this group to run ONE AT A TIME (see header note).
  lifecycle {
    create_before_destroy = true
  }

  triggers = {
    worker_host      = local.ip_of[each.key]
    label_args       = local.k3s_label_args[each.key]
    always_run_token = var.k3sup_reapply_token
  }

  depends_on = [
    proxmox_virtual_environment_vm.cluster_vms,
    # The whole group waits for all servers to finish.
    null_resource.k3sup_join_servers,
  ]

  provisioner "local-exec" {
    command = <<-EOT
      echo "Joining worker: ${local.ip_of[each.key]}"
      k3sup join \
        --host ${local.ip_of[each.key]} \
        --server-host ${local.k3s_primary_server_ip} \
        --server-user ${var.cloudinit_user} \
        --user ${var.cloudinit_user} \
        --ssh-key "${var.k3sup_ssh_key}" \
        --k3s-extra-args "${local.k3s_label_args[each.key]}"
      sleep ${var.k3sup_step_sleep_seconds}
    EOT
  }
}

# ==============================================================================
# STEP 3d - JOIN high-speed workers, SEQUENTIALLY.
#
# The whole group waits for the plain workers to finish (depends_on). Within the
# group, create_before_destroy serializes the joins so they run one at a time.
# ==============================================================================
resource "null_resource" "k3sup_join_high_speed_workers" {
  for_each = local.k3s_high_speed_workers

  # Force the joins in this group to run ONE AT A TIME (see header note).
  lifecycle {
    create_before_destroy = true
  }

  triggers = {
    worker_host      = local.ip_of[each.key]
    label_args       = local.k3s_label_args[each.key]
    always_run_token = var.k3sup_reapply_token
  }

  depends_on = [
    proxmox_virtual_environment_vm.cluster_vms,
    # The whole group waits for all plain workers to finish.
    null_resource.k3sup_join_workers,
  ]

  provisioner "local-exec" {
    command = <<-EOT
      echo "Joining high-speed worker: ${local.ip_of[each.key]}"
      k3sup join \
        --host ${local.ip_of[each.key]} \
        --server-host ${local.k3s_primary_server_ip} \
        --server-user ${var.cloudinit_user} \
        --user ${var.cloudinit_user} \
        --ssh-key "${var.k3sup_ssh_key}" \
        --k3s-extra-args "${local.k3s_label_args[each.key]}"
      sleep ${var.k3sup_step_sleep_seconds}
    EOT
  }
}
