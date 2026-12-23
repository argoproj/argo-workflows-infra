output "compartment_ocid" {
  value = oci_identity_compartment.main.id
}

output "backend_hcl" {
  description = "Contents for backend.hcl in both tofu roots."
  value       = <<-EOT
    endpoints = {
      s3 = "https://${data.oci_objectstorage_namespace.main.namespace}.compat.objectstorage.${var.region}.oraclecloud.com"
    }

    shared_credentials_files = ["~/.oci/tofu-state-credentials"]
    profile                  = "oci-tofu-state"
  EOT
}
