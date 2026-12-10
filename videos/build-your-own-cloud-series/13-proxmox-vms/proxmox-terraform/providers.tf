terraform {
  required_version = ">= 1.4.0"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # Pessimistic constraint: allow >= 0.60.0 but block the 1.0 line, which
      # the provider has flagged for breaking changes. The lockfile pins the
      # exact patch version actually used.
      version = ">= 0.60.0, < 1.0.0"
    }

    # null provider backs the null_resource + local-exec k3sup bootstrap
    # (step 3) defined in k3sup.tf.
    null = {
      source  = "hashicorp/null"
      version = ">= 3.2.0"
    }
  }
}

# Proxmox Virtual Environment provider
#
# Credentials are supplied via environment variables (the provider reads these
# automatically when the matching argument is omitted). This keeps secrets out
# of any *.tf / *.tfvars file. See README.md -> "Authentication".
#
#   PROXMOX_VE_ENDPOINT           e.g. https://proxmox-host:8006/
#   PROXMOX_VE_API_TOKEN          user@realm!id=secret   (recommended)
#   PROXMOX_VE_USERNAME           (alternative to api_token)
#   PROXMOX_VE_PASSWORD           (alternative to api_token)
#   PROXMOX_VE_INSECURE           "true" for self-signed certs
#   PROXMOX_VE_SSH_USERNAME       PAM user used for SSH snippet uploads
#   PROXMOX_VE_SSH_PRIVATE_KEY    PEM key, if not using an ssh-agent
#   PROXMOX_VE_SSH_PASSWORD       if not using an ssh-agent
provider "proxmox" {
  # endpoint / api_token / username / password / insecure are intentionally
  # omitted so the provider falls back to the PROXMOX_VE_* environment variables.

  ssh {
    # agent = true lets the provider use your ssh-agent (SSH_AUTH_SOCK).
    # Set PROXMOX_VE_SSH_USERNAME so the provider knows which PAM user to use.
    agent = true
  }
}
