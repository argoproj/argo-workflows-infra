data "oci_containerengine_cluster_kube_config" "main" {
  cluster_id    = oci_containerengine_cluster.main.id
  token_version = "2.0.0"
}

output "cluster_ocid" {
  value = oci_containerengine_cluster.main.id
}

output "api_public_endpoint" {
  value = oci_containerengine_cluster.main.endpoints[0].public_endpoint
}

output "api_private_endpoint" {
  value = oci_containerengine_cluster.main.endpoints[0].private_endpoint
}

output "kubeconfig" {
  description = "Gets a short-lived token from the OCI CLI on each use, so it holds no credential itself."
  value       = data.oci_containerengine_cluster_kube_config.main.content
  sensitive   = true
}

output "dns_nameservers" {
  description = "NS records that argoproj.io needs for the DNS zone."
  value       = sort([for ns in oci_dns_zone.main.nameservers : "${trimsuffix(ns.hostname, ".")}."])
}

output "external_dns_config" {
  description = "oci.yaml for external-dns. It holds no credentials, only identifiers."
  value = yamlencode({
    auth = {
      region              = var.region
      useWorkloadIdentity = true
    }
    compartment = var.compartment_ocid
  })
}

output "oidc_issuer" {
  description = "Public issuer URL for the cluster's service account tokens."
  value       = oci_containerengine_cluster.main.open_id_connect_discovery_endpoint
}
