# These can't be changed on a live cluster: cni_type, endpoint_config,
# kms_key_id, the pod and service CIDRs, compartment and VCN. Enhanced can't go
# back to Basic either. prevent_destroy makes such a change fail at plan time
# rather than replace the cluster.
resource "oci_containerengine_cluster" "main" {
  compartment_id     = var.compartment_ocid
  vcn_id             = oci_core_vcn.main.id
  name               = "argo-workflows"
  kubernetes_version = var.kubernetes_version
  type               = "ENHANCED_CLUSTER"

  endpoint_config {
    is_public_ip_enabled = true
    subnet_id            = oci_core_subnet.api.id
    nsg_ids              = [oci_core_network_security_group.main["api"].id]
  }

  cluster_pod_network_options {
    cni_type = "OCI_VCN_IP_NATIVE"
  }

  options {
    # Publishes the keys that sign service account tokens, so that outside
    # services such as octo-sts can check who a workload is.
    open_id_connect_discovery {
      is_open_id_connect_discovery_enabled = true
    }

    service_lb_config {
      load_balancer_subnet_sets {
        subnet_ids = [oci_core_subnet.lb.id]
        visibility = "PUBLIC"
      }
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

data "oci_identity_availability_domains" "all" {
  compartment_id = var.compartment_ocid
}

data "oci_containerengine_node_pool_option" "all" {
  node_pool_option_id = "all"
  compartment_id      = var.compartment_ocid
}

locals {
  system_node_image_id = one([
    for source in data.oci_containerengine_node_pool_option.all.sources :
    source.image_id if source.source_name == var.system_node_image_name
  ])
}

# A small permanent pool for cluster services.
resource "oci_containerengine_node_pool" "system" {
  compartment_id     = var.compartment_ocid
  cluster_id         = oci_containerengine_cluster.main.id
  name               = "system"
  kubernetes_version = var.kubernetes_version
  node_shape         = var.system_node_shape

  node_shape_config {
    ocpus         = var.system_node_ocpus
    memory_in_gbs = var.system_node_memory_gbs
  }

  node_source_details {
    source_type             = "IMAGE"
    image_id                = local.system_node_image_id
    boot_volume_size_in_gbs = 50
  }

  node_config_details {
    size    = var.system_node_count
    nsg_ids = [oci_core_network_security_group.main["workers"].id]

    node_pool_pod_network_option_details {
      cni_type          = "OCI_VCN_IP_NATIVE"
      max_pods_per_node = var.system_node_max_pods
      pod_subnet_ids    = [oci_core_subnet.pods.id]
      pod_nsg_ids       = [oci_core_network_security_group.main["pods"].id]
    }

    dynamic "placement_configs" {
      for_each = data.oci_identity_availability_domains.all.availability_domains
      content {
        availability_domain = placement_configs.value.name
        subnet_id           = oci_core_subnet.workers.id
      }
    }
  }

  # Replace nodes one at a time when the version, image or shape changes.
  node_pool_cycling_details {
    is_node_cycling_enabled = true
    maximum_surge           = "1"
    maximum_unavailable     = "0"
  }

  lifecycle {
    precondition {
      condition     = local.system_node_image_id != null
      error_message = "OKE does not offer the node image ${var.system_node_image_name}."
    }

    precondition {
      condition     = strcontains(var.system_node_image_name, "-OKE-${trimprefix(var.kubernetes_version, "v")}-")
      error_message = "system_node_image_name is not built for Kubernetes ${var.kubernetes_version}."
    }
  }

  # Nodes can't join until they can reach the API endpoint.
  depends_on = [oci_core_network_security_group_security_rule.main]
}
