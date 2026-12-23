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
