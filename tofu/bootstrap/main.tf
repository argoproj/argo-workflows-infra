resource "oci_identity_compartment" "main" {
  compartment_id = var.tenancy_ocid
  name           = "argo-workflows"
  description    = "Argo Workflows project infrastructure"
  enable_delete  = false
}

data "oci_objectstorage_namespace" "main" {
  compartment_id = var.tenancy_ocid
}

resource "oci_objectstorage_bucket" "state" {
  compartment_id = oci_identity_compartment.main.id
  namespace      = data.oci_objectstorage_namespace.main.namespace
  name           = "argo-workflows-tofu-state"
  access_type    = "NoPublicAccess"
  versioning     = "Enabled"

  lifecycle {
    prevent_destroy = true
  }
}
