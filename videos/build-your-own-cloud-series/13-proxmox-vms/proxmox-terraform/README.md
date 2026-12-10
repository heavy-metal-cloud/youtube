# Proxmox Terraform

Check out my YouTube Channel for more videos and content!
- [https://www.youtube.com/@HeavyMetalCloud](https://www.youtube.com/@HeavyMetalCloud)

Terraform port of the bash scripts in this directory. It builds the Proxmox
templates, clones the k3s cluster VMs, and bootstraps a **k3s** Kubernetes
cluster on them using **k3sup** — all from a single, declarative config.

| Bash script | Terraform file |
|-------------|----------------|
| `templates-ceph.sh` | `templates.tf` (`templates["worker-ceph"]`, vm 1000) |
| `templates-control-plane-local.sh` | `templates.tf` (`templates["cp-<node>"]`, 1138/2138/3138) |
| `templates-local.sh` | `templates.tf` (`templates["worker-hs-<node>"]`, 1015/1025/1035) |
| `k8s-cluster-cp-worker-vms.sh` | `vm.tf` (`cluster_vms`) |
| *(k3sup bootstrap)* | `k3sup.tf` (`null_resource` + `local-exec`) |

> The `templates[...]` keys above are entries in the **`templates` map** in
> `terraform.tfvars` (schema in `variables.tf`). `templates.tf` simply renders
> that map — to add or remove a template, edit the map, not the `.tf` file.

## Dependencies
Running terraform requires a few dependencies on the server where you will be executing the Terraform command:

### Install Terraform 
Follow the guide at [../../../../app-deploy-automation/terraform/TERRAFORM_INSTALL.md](../../../../app-deploy-automation/terraform/TERRAFORM_INSTALL.md)

### Install k3sup
To install Kubernetes install the k3sup tooling at:
[../../../../downstream-cluster-using-k3sup/K3SUP_INSTALLATION.md](../../../../downstream-cluster-using-k3sup/K3SUP_INSTALLATION.md)

### Install Helm
To install Kubernetes workloads, install helm:
[https://helm.sh/docs/intro/install](https://helm.sh/docs/intro/install)

## Quick start

Want to get running fast? Set the environment variables, edit your topology in
`terraform.tfvars`, then apply.

### 1. Export the required environment variables

Credentials come from the environment (never from `terraform.tfvars`). These are
the variables you need:

```shell
# --- Proxmox connection + auth (the bpg/proxmox provider reads these) ---
export PROXMOX_VE_ENDPOINT="https://proxmox01.heavymetalcloud.lan:8006/"
export PROXMOX_VE_API_TOKEN='tf-service-acct@pam!secret-proxmox-token=<your-secret>'
export PROXMOX_VE_INSECURE="true"          # only for self-signed certs

# --- SSH: needed for cloud-init snippet uploads (sets per-VM hostnames) ---
export PROXMOX_VE_SSH_USERNAME="root"
export PROXMOX_VE_SSH_PRIVATE_KEY="$(cat ~/.ssh/id_rsa)"
# (or use an ssh-agent and omit the key/password vars - see Authentication below)

# --- k3sup: the key used to SSH into the cluster VMs to bootstrap k3s ---
export MY_SSH_KEY=~/.ssh/id_rsa
```

| Variable | Required for | Notes |
|----------|--------------|-------|
| `PROXMOX_VE_ENDPOINT` | provider | e.g. `https://host:8006/` |
| `PROXMOX_VE_API_TOKEN` | provider | `user@realm!id=secret` (recommended over user/pass) |
| `PROXMOX_VE_INSECURE` | provider | `"true"` for self-signed certs |
| `PROXMOX_VE_SSH_USERNAME` | provider (snippet uploads) | PAM user, usually `root` |
| `PROXMOX_VE_SSH_PRIVATE_KEY` | provider (snippet uploads) | omit if using an ssh-agent |
| `MY_SSH_KEY` | k3sup | private key that logs into the cluster VMs |

> Your SSH public key must be authorized on every node you touch: `/root/.ssh/authorized_keys`
> on the Proxmox hosts (for snippet uploads) **and** on the cluster VMs (for
> k3sup as `var.cloudinit_user`, default `ubuntu`). Quick check:
> `ssh root@<proxmox-node-ip>` and `ssh ubuntu@<cluster-vm-ip>` should both log
> in without a password prompt.

> Tip: keep the exports in a file **outside** the repo (e.g. `~/.pve-env`) and
> `source` it before running Terraform, rather than committing secrets.

### 2. Configure your topology

```bash
cp terraform.tfvars.example terraform.tfvars
# edit image_name, storage names, and the cluster_nodes map
```

### 3. Run Terraform

```bash
cd proxmox-terraform
terraform init
terraform plan
terraform apply -parallelism=3
```

Terraform creates the templates first, then clones and boots the VMs, then runs
the k3sup bootstrap in order. Use `-parallelism=3` to avoid cross-node
clone/import races (recommended).

When it finishes, `terraform output k3s_topology` shows the k3s plan, and the
kubeconfig is written locally to `var.k3sup_local_kubeconfig_path`.

The rest of this document explains each piece in detail.

## Files

- `providers.tf` – provider + version requirements
- `variables.tf` – all input variables, including the **`cluster_nodes`** and **`templates`** map schemas
- `templates.tf` – renders the `templates` map (from `terraform.tfvars`) into Proxmox templates (vm 1000, 1015/1025/1035, 1138/2138/3138)
- `vm.tf` – the cluster VM deployment (per-VM cloud-init + clone resource, `depends_on` templates)
- `k3sup.tf` – the k3s bootstrap (install primary → join servers → join workers → join high-speed workers)
- `outputs.tf` – useful outputs (cluster VMs, k3s topology, templates)
- `main.tf` – intentionally empty (kept as a pointer; everything moved to the files above)
- `terraform.tfvars.example` – copy to `terraform.tfvars` and edit
- `.gitattributes` – forces LF (Unix) line endings for all Terraform/shell/doc files

> **Line endings:** these configs are applied from an Ubuntu server, so all
> files use LF newlines. `.gitattributes` pins `*.tf`, `*.tfvars`, `*.md`, `*.sh`
> to `eol=lf` so they stay Unix-formatted even when edited on Windows.

## The single source of truth: `cluster_nodes` and `templates`

Two maps in `terraform.tfvars` (schemas in `variables.tf`) describe the entire
cluster. Edit only these — never the `.tf` files — to change the deployment.

### `cluster_nodes` (the VMs)

Everything about the cluster VMs lives in **one map** — `cluster_nodes`. It drives:

- which VMs get cloned, onto which node, from which template
- where each VM's **cloud-init** lives (ceph vs local storage)
- each VM's Proxmox **tags**
- whether and how each VM joins **k3s** (`role`, `order`, `labels`)

**Delete an entry and the VM, its cloud-init snippet, and its k3s join all
disappear together.**

Each entry looks like this:

```hcl
"1501" = {
  name        = "k3s-cp-hs-01"
  target_node = "proxmox01"          # node the VM lands on
  source_node = "proxmox01"          # node the template lives on (cross-node clone)
  template_id = 1138                 # template to clone (must match a vm_id in the templates map)
  ip_cidr     = "192.168.3.101/24"   # static IPv4 in CIDR form
  storage_type = "local"             # "ceph" | "local" (informational grouping)

  # cloud-init, set per node so ceph vs local VMs can point at their own storage
  cloudinit_datastore_id      = "local-lvm"
  cloudinit_user_data_file_id = "local:snippets/cloud-config-user.yaml"
  cloudinit_snippet_storage   = "local"         # needs the 'snippets' content type

  tags = ["k8s-control-plane", "local-storage"]

  k3s = {
    enabled = true
    role    = "primary_server"       # primary_server | server | worker | high_speed_worker
    order   = 1                       # bootstrap order (lower first); give the primary the lowest
    labels  = {}                       # k8s node labels, e.g. { node-type = "high-speed" }
  }
}
```

### Validations

`variables.tf` enforces:
- `storage_type` must be `"ceph"` or `"local"`
- `k3s.role` must be one of `primary_server`, `server`, `worker`, `high_speed_worker`
- **at most one** node may be the `primary_server`

### `templates` (the Proxmox templates)

The templates that the VMs are cloned from live in a parallel **`templates`**
map — same pattern, same file. Each entry is fully self-contained, so you add or
remove a template by editing the map (no Terraform code changes). `templates.tf`
just renders it with `for_each`.

Each entry looks like this:

```hcl
"cp-proxmox01" = {
  name              = "k3s-cp-hs-proxmox01-medium"
  node              = "proxmox01"     # node the template is built on
  vm_id             = 1138            # the Proxmox VM id for this template
  datastore         = "local-lvm"     # datastore the imported disk lives on (scsi0)
  cores             = 2
  memory_mb         = 4096
  disk_gb           = 15
  tags              = ["k8s-template", "k8s-control-plane", "local-storage"]
  ci_datastore      = "local-lvm"     # cloud-init drive (ide2) datastore
  user_data_file_id = "cephfs:snippets/cloud-config-user.yaml"
}
```

**Keep the two maps in sync:** a `cluster_nodes` entry's `template_id` must match
the `vm_id` of the `templates` entry it clones (you assign these ids manually).

`variables.tf` enforces for templates: `cores >= 1`, `memory_mb >= 512`,
`disk_gb >= 1`, and **unique `vm_id`** across all templates.

## How templates & VMs are handled

Terraform owns **both** the templates and the cluster VMs. The templates are
described in the **`templates` map** in `terraform.tfvars` (one entry per
template: name, node, vm_id, datastore, sizing, tags, cloud-init). `templates.tf`
renders that map — building the 7 Proxmox templates (vm 1000, 1015/1025/1035,
1138/2138/3138) by importing the cloud image that already lives on the shared
`cephfs` datastore (`var.image_storage` / `var.image_name`) via `disk.file_id`,
then converting each VM into a template with `template = true`. `vm.tf` clones
the cluster VMs from those templates. To add or remove a template, edit the map.

**Hard dependency:** the `cluster_vms` resource declares `depends_on` on the
template resource, so Terraform will always create (and convert) the templates
**before** cloning any VM. You do not need to run the bash `templates-*.sh`
scripts anymore — they are kept only as a manual fallback.

## How the k3s cluster is bootstrapped (k3sup)

After the VMs are created and booted, `k3sup.tf` bootstraps k3s by running
`k3sup` over SSH from the machine running Terraform. It is **STEP 3** of the
pipeline:

```
1. templates.tf   -> build Proxmox templates
2. vm.tf          -> clone cluster VMs from those templates
3. k3sup.tf       -> bootstrap k3s on the running VMs
```

The k3s topology is **derived from `cluster_nodes`** — only nodes with
`k3s.enabled = true` participate, and `k3s.role` decides which command runs:

| `k3s.role` | k3sup action |
|------------|--------------|
| `primary_server` | `k3sup install` (seeds the cluster, writes the local kubeconfig) |
| `server` | `k3sup join --server` (HA control plane) |
| `worker` | `k3sup join` (plain worker) |
| `high_speed_worker` | `k3sup join` (worker; add `labels = { node-type = "high-speed" }`) |

**Ordering** is enforced two ways:
- `depends_on` chains the four groups in sequence: install primary → join
  servers → join workers → join high-speed workers.
- Every k3sup resource also `depends_on` the cluster VMs, so nothing runs until
  all VMs exist.
- `k3s.order` is stored and shown in the `k3s_topology` output (advisory for now
  — the role-grouped `depends_on` is what enforces execution order).

**Prerequisites for the k3sup step:**
- `k3sup` must be installed and on `PATH` on the machine running Terraform.
- The SSH private key (`var.k3sup_ssh_key`) must log in as `var.cloudinit_user`
  (default `ubuntu`) to every participating VM IP.
- VMs must be booted and have finished cloud-init (SSH reachable).

**Server args** (traefik/servicelb disabled, a node taint) are shared constants
in `k3sup.tf`; per-node `labels` are rendered into `--node-label k=v`.

> **k3sup is NOT idempotent.** Re-running `install`/`join` against a node that
> is already in the cluster will fail. These resources only run on **create**.
> To deliberately re-bootstrap: `terraform state rm` (or `taint`) the k3sup
> resources and `apply` again — **only against freshly created VMs**. To tear the
> cluster down, destroy the VMs and re-provision; k3sup has no uninstall mode.

### Useful outputs

- `cluster_vms` – deployed VMs keyed by VM id (name, node, id, storage_type, IP)
- `k3s_topology` – the derived k3s bootstrap plan (only `k3s.enabled` nodes)
- `templates` – all Proxmox templates keyed by their `templates` map key (from `terraform.tfvars`)

## Create a Proxmox Service Account (user) for Terraform authentication
>(REFERENCE:
> - [https://austinsnerdythings.com/2021/09/01/how-to-deploy-vms-in-proxmox-with-terraform/](https://austinsnerdythings.com/2021/09/01/how-to-deploy-vms-in-proxmox-with-terraform/))

First, we will set up a service account user in Proxmox to allow Terraform to provision resources from the Proxmox cluster.

From the Proxmox UI, go to:
- `Datacenter`

Next from the main window (left-hand side menu) select the following:
- `Permissions` -> `Users`

Click the `Add` button:
- **User name**: In my case, I will be using `tf-service-acct`
- **Realm**: Select `Linux PAM Standard Authentication`
- Click the `Add` button.

### Create an API key for the Proxmox service account
Again, from the Proxmox UI, go to:
- `Datacenter`

Next from the main window (left-hand side menu) select the following:
- `Permissions` -> `API Tokens`

Click the `Add` button:
- **User**: In my case, I will be selecting `tf-service-acct` from the previous step
- **Token ID**: You can enter anything here. I will use `secret-proxmox-token`
- **Privilege Separation**: `Unchecked`
- Click the `Add` button.

A token ID and secret will be generated, an example of this would be something like:
- Token ID: `tf-service-acct@pam!secret-proxmox-token`
- Secret: `5662626e-b7b9-4ccc-a198-8fa73c486e6f`

>(IMPORTANT!!!!! Save this secret, as it will not appear again.)

### Add Permissions to the User
Again, from the Proxmox UI, go to:
- `Datacenter`

Next from the main window (left-hand side menu) select the following:
- `Permissions`

Click the `Add` -> `User Permission` button:
- **Path**: `/`
- **User**: Select the user you just created. I will use `tf-service-acct@pam`
- **Role**: `Administrator`
- Click the `Add` button.

You can also make things more granular by specifying a specific role, like this:

Click the `Add` -> `User Permission` button:
- **Path**: `/`
- **User**: Select the user you just created. I will use `tf-service-acct@pam`
- **Role**: `PVEVMAdmin`
- Click the `Add` button.

Create another permission for Storage:

Click the `Add` -> `User Permission` button:
- **Path**: `/storage/local-lvm`
- **User**: Select the user you just created. I will use `tf-service-acct@pam`
- **Role**: `Administrator`
- Click the `Add` button.

Repeat this process for any other Proxmox resource paths that you will need access to.

## Authentication (environment variables)

You do **not** need to put credentials in `terraform.tfvars`. The `bpg/proxmox`
provider reads its settings from environment variables, so you can keep all
secrets out of any file that touches disk in your repo.

### Recommended: API token

Create an API token in Proxmox (Datacenter → Permissions → API Tokens), then:

```bash
# Linux / macOS
export PROXMOX_VE_ENDPOINT="https://proxmox-host:8006/"
export PROXMOX_VE_API_TOKEN="root@pam!terraform=00000000-0000-0000-0000-000000000000"
export PROXMOX_VE_INSECURE="true"   # only for self-signed certs

# Windows PowerShell
$env:PROXMOX_VE_ENDPOINT   = "https://proxmox-host:8006/"
$env:PROXMOX_VE_API_TOKEN  = "root@pam!terraform=00000000-0000-0000-0000-000000000000"
$env:PROXMOX_VE_INSECURE   = "true"
```

### Alternative: username / password

```bash
export PROXMOX_VE_ENDPOINT="https://proxmox-host:8006/"
export PROXMOX_VE_USERNAME="root@pam"
export PROXMOX_VE_PASSWORD="your-password"
export PROXMOX_VE_INSECURE="true"
```

### SSH (needed for cloud-init snippet uploads)

The per-VM cloud-init `meta-data` files (which set unique guest hostnames) are
uploaded via the provider's SSH connection, so SSH must be configured even
though disk import now uses the API (`file_id`). Use an ssh-agent with your key
loaded (`ssh-add`), and tell the provider which PAM user to log in as:

```bash
export PROXMOX_VE_SSH_USERNAME="root"
# If you are NOT using an ssh-agent, provide a key or password instead:
# export PROXMOX_VE_SSH_PRIVATE_KEY="$(cat ~/.ssh/id_rsa)"
# export PROXMOX_VE_SSH_PASSWORD="your-ssh-password"
```

### SSH key trusted on every node (k3sup + snippet uploads)

Both the provider's snippet uploads and the k3sup bootstrap connect over SSH, so
your public key must be authorized on every node you touch — the Proxmox hosts
(for snippet uploads as the SSH user) **and** the cluster VMs (for k3sup as
`var.cloudinit_user`). Quick check:

```bash
# Should log in without a password prompt:
ssh root@<proxmox-node-ip>
ssh ubuntu@<cluster-vm-ip>
```

### Supported environment variables

| Variable | Provider argument | Notes |
|----------|-------------------|-------|
| `PROXMOX_VE_ENDPOINT` | `endpoint` | e.g. `https://host:8006/` |
| `PROXMOX_VE_API_TOKEN` | `api_token` | `user@realm!id=secret` (recommended) |
| `PROXMOX_VE_USERNAME` | `username` | used when not using an API token |
| `PROXMOX_VE_PASSWORD` | `password` | used when not using an API token |
| `PROXMOX_VE_INSECURE` | `insecure` | `true` for self-signed certs |
| `PROXMOX_VE_SSH_USERNAME` | `ssh.username` | PAM user for SSH uploads |
| `PROXMOX_VE_SSH_PRIVATE_KEY` | `ssh.private_key` | PEM key, if not using ssh-agent |
| `PROXMOX_VE_SSH_PASSWORD` | `ssh.password` | if not using ssh-agent |

### Keep `terraform.tfvars` for non-secret values only

Since credentials now come from the environment, your `terraform.tfvars` only
needs the non-secret settings (image path, storage names, and the `templates`
and `cluster_nodes` maps):

```bash
cp terraform.tfvars.example terraform.tfvars
# edit the non-secret values (image_name, storage names, templates, cluster_nodes, ...)
```

> Tip: load the exports from a file **outside** the repo (e.g. `~/.pve-env`) and
> `source` it before running Terraform, or use a secret manager / CI secret store.

## Important notes

1. **Single source of truth.** The cluster topology lives in the `cluster_nodes`
   map in `terraform.tfvars`. Add/remove VMs, change their storage class, tags,
   and k3s membership there. `k3sup.tf` derives the k3s plan from the same map,
   so removing an entry removes the VM, its cloud-init, and its k3s join at once.

2. **Cross-node cloning.** The `clone` block sets `node_name = each.value.source_node`.
   This is the equivalent of the bash `pvesh create /nodes/$SOURCE_NODE/.../clone` and
   is what fixes the `unable to find configuration file for VM ... on node ...` error.
   Keep `source_node` accurate in each `cluster_nodes` entry.

3. **Templates are managed by Terraform.** The templates are defined in the
   `templates` map in `terraform.tfvars` and rendered by `templates.tf`, which
   builds all 7 templates (vm 1000, 1015/1025/1035, 1138/2138/3138) by importing
   the cloud image from the shared datastore via `disk.file_id` and converting
   each to a template with `template = true`. Add or remove templates by editing
   that map. The `cluster_vms` resource in `vm.tf` declares `depends_on` on those
   templates, so template creation is a **hard ordering dependency** before any
   VM is cloned. The bash `templates-*.sh` scripts in the parent directory are
   now only a manual fallback.

4. **Cloud-init is per node.** Each `cluster_nodes` entry sets its own
   `cloudinit_datastore_id`, `cloudinit_user_data_file_id`, and
   `cloudinit_snippet_storage`, so ceph-backed VMs use the ceph cloud-init
   location and local-storage VMs use the local one. The snippet storage must
   have the Proxmox **"snippets"** content type enabled and be reachable by the
   target node, e.g. `cephfs:snippets/cloud-config-user.yaml`. (Templates carry
   their own cloud-init placement per entry via `ci_datastore` /
   `user_data_file_id` in the `templates` map.)

5. **Power state.** `started = true` / `on_boot = true` mirror the bash `qm start`
   step so VMs boot after creation.

6. **k3sup idempotency.** The k3sup resources only run on **create** and are not
   idempotent. See the [k3s bootstrap](#how-the-k3s-cluster-is-bootstrapped-k3sup)
   section for how to safely re-run the bootstrap.

7. **Credentials.** Provide credentials via environment variables (see
   [Authentication](#authentication-environment-variables)) rather than committing
   them to `terraform.tfvars`. Keep `terraform.tfvars` for non-secret values only,
   and add it to `.gitignore` anyway as a safety net.

## Troubleshooting

### `cfs-lock 'storage-<pool>' error: got lock request timeout` (HTTP 500)

**Symptom:**

```
Error: All attempts fail:
#1: received an HTTP 500 response - Reason: cfs-lock 'storage-ceph-pool-01'
    error: got lock request timeout
  with proxmox_virtual_environment_vm.cluster_vms["311"],
```

**Cause:** Proxmox takes a cluster-wide lock on a storage (here `ceph-pool-01`)
whenever a VM is cloned onto it. When several VMs clone onto the **same** storage
at once (all the ceph workers share `ceph-pool-01`), they contend for that one
lock. On a slow network (e.g. 1 GbE) the full-clone disk copy is slow enough that
the lock wait exceeds Proxmox's internal timeout and the request fails with 500.

**Fix:** lower Terraform's parallelism so only one clone holds the lock at a
time. Re-run the apply — Terraform skips everything already created and only
retries the failed/pending VMs:

```shell
terraform apply -parallelism=1
```

`-parallelism=2` often works too, but `1` is the safe choice for Ceph on a slow
network. Once all VMs exist and it reaches the k3sup step, parallelism no longer
matters (the k3sup steps run sequentially via their `depends_on` chain).

> Optionally, the `bpg/proxmox` provider also has a `task_timeout` argument
> (env `PROXMOX_VE_TASK_TIMEOUT`, default `300s`) for long-running clone/import
> tasks. Raising it can help, but the `cfs-lock` timeout itself is enforced by
> Proxmox, so lowering parallelism is the more dependable fix.

### `clone failed: lvcreate ... Logical Volume "vm-<id>-cloudinit" already exists`

**Symptom:**

```
Error: VM clone
  with proxmox_virtual_environment_vm.cluster_vms["315"],
task "...qmclone:1035..." failed to complete with exit code:
clone failed: lvcreate 'pve/vm-315-cloudinit' error:
  Logical Volume "vm-315-cloudinit" already exists in volume group "pve"
```

**Cause:** a previous apply **errored partway through** a clone (commonly right
after the lock-timeout issue above). Proxmox created the disk LVs for the clone
but never finished, and did not clean them up. The orphaned logical volume(s)
remain, so every retry hits "already exists." Terraform has no state for the
half-created VM, so it cannot clean the leftovers up for you.

**Fix:** remove the orphaned volumes on the **target node**, then re-apply.

1. SSH to the node that hosts the VM (the `target_node` for that entry):

   ```shell
   ssh root@proxmox03
   ```

2. Inspect what's left over (replace `315` with the failing VM id):

   ```shell
   lvs | grep 315      # look for vm-315-cloudinit and any vm-315-data-N
   qm list             # should show nothing (Terraform never finished it)
   ```

3. Remove the orphaned LVs and any half-created VM config:

   ```shell
   lvremove -f pve/vm-315-cloudinit
   # if lvs also showed data disks:
   # lvremove -f pve/vm-315-data-0
   # lvremove -f pve/vm-315-data-1
   qm destroy 315 --purge   # harmless if the VM doesn't exist
   ```

   > **If `lvremove` says the volume is "in use" / busy**, do **not** force-remove
   > it while a VM is actually running (that can corrupt data). Release the disk
   > first, in this order:
   >
   > ```shell
   > # a) Find what's holding it:
   > qm list | grep 315
   > ps aux | grep "vm 315" | grep -v grep
   > dmsetup ls | grep 315
   >
   > # b) If a (half-created) VM or qemu process exists, stop + destroy it so
   > #    Proxmox releases the disk itself:
   > qm stop 315                 # ignore "not running" errors
   > qm destroy 315 --purge
   >
   > # c) If the LV is still mapped in device-mapper, deactivate it:
   > lvchange -an pve/vm-315-cloudinit
   > #    (or the whole VG if many are stuck AND no other VM uses it:
   > #     vgchange -an pve)
   >
   > #    If it still reports busy, find the holder and kill any stale qemu:
   > fuser -vm /dev/pve/vm-315-cloudinit
   > lsof /dev/pve/vm-315-cloudinit
   > # kill -9 <pid>   # only for a confirmed stale kvm/qemu process
   > ```
   >
   > Then retry `lvremove -f pve/vm-315-cloudinit`.

4. Verify it's clean, then exit:

   ```shell
   lvs | grep 315      # should return nothing
   qm list          # should not appear
   exit
   ```

5. Re-apply (Terraform retries only the missing VM):

   ```shell
   terraform apply -parallelism=1
   ```

> **Check for other orphans.** A run that failed on multiple VMs can leave
> half-clones on several nodes. While SSH'd in, scan for leftovers belonging to
> VMs Terraform thinks don't exist yet, e.g.:
>
> ```shell
> lvs | grep -E 'vm-(315|115|215|1501|1502|1503)-'
> ```
>
> Only remove LVs for VMs that are **not** in `terraform state list` and **not**
> running (`qm list`). Leave any VM Terraform tracks and boots happily alone.

### General: resuming a partially-applied cluster

Because the templates → VMs → k3sup steps are split into separate resources, you
can usually recover from a failed apply by:

1. Fixing the underlying issue (storage lock → lower parallelism; orphaned
   volumes → remove them as above).
2. Re-running `terraform apply -parallelism=1`.

If a **k3sup** step failed and you need to re-run just the bootstrap against
fresh VMs, see the [k3s bootstrap](#how-the-k3s-cluster-is-bootstrapped-k3sup)
section — `terraform state rm` the relevant `null_resource` and apply again
(only against freshly created VMs, since k3sup is not idempotent).
