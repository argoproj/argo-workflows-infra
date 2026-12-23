# State is kept in OCI Object Storage. OpenTofu has no OCI backend, so this
# uses the s3 backend against OCI's S3-compatible API. No AWS account is
# involved. The endpoint and credentials file come from backend.hcl.
terraform {
  backend "s3" {
    bucket = "argo-workflows-tofu-state"
    key    = "bootstrap.tfstate"
    region = "us-ashburn-1"

    use_path_style = true
    use_lockfile   = true

    # OCI has none of the AWS APIs these would call.
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }

  # Renaming the key provider or method makes existing state unreadable.
  encryption {
    key_provider "pbkdf2" "passphrase" {
      passphrase = var.state_passphrase
    }

    method "aes_gcm" "default" {
      keys = key_provider.pbkdf2.passphrase
    }

    state {
      method   = method.aes_gcm.default
      enforced = true
    }

    plan {
      method   = method.aes_gcm.default
      enforced = true
    }
  }
}

variable "state_passphrase" {
  description = "Passphrase that encrypts state and plan files. Set it with TF_VAR_state_passphrase, not in a tfvars file."
  type        = string
  sensitive   = true
}
