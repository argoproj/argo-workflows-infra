# argoproj.io is hosted elsewhere and delegates this zone here with NS records.
# A new zone can get different nameservers, which would break the delegation.
resource "oci_dns_zone" "main" {
  compartment_id = var.compartment_ocid
  name           = var.dns_zone
  zone_type      = "PRIMARY"

  lifecycle {
    prevent_destroy = true
  }
}

# external-dns authenticates as its Kubernetes service account, so there is no
# key to store.
resource "oci_identity_policy" "external_dns" {
  compartment_id = var.compartment_ocid
  name           = "external-dns"
  description    = "Lets external-dns manage DNS records"
  statements = [
    join(" ", [
      "Allow any-user to manage dns in compartment id ${var.compartment_ocid} where all {",
      join(", ", [
        "request.principal.type = 'workload'",
        "request.principal.cluster_id = '${oci_containerengine_cluster.main.id}'",
        "request.principal.namespace = 'external-dns'",
        "request.principal.service_account = 'external-dns'",
      ]),
      "}",
    ]),
  ]
}
