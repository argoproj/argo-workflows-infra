resource "oci_core_vcn" "main" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = ["10.0.0.0/16"]
  display_name   = "argo-workflows"
  dns_label      = "argowf"
}

# Every subnet would otherwise get the VCN's default security list, which
# allows SSH from anywhere. Security lists add to NSG rules, so attach an empty
# one and let the NSGs in security.tf decide everything.
resource "oci_core_security_list" "empty" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "empty"
}

resource "oci_core_subnet" "api" {
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.main.id
  cidr_block        = "10.0.0.0/28"
  display_name      = "api"
  dns_label         = "api"
  route_table_id    = oci_core_route_table.public.id
  security_list_ids = [oci_core_security_list.empty.id]
}

# Load balancers are created by the cluster, so their rules are on the subnet
# rather than in an NSG. The matching worker rules are in security.tf.
resource "oci_core_subnet" "lb" {
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.main.id
  cidr_block        = "10.0.1.0/24"
  display_name      = "lb"
  dns_label         = "lb"
  route_table_id    = oci_core_route_table.public.id
  security_list_ids = [oci_core_security_list.lb.id]
}

resource "oci_core_security_list" "lb" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "lb"

  dynamic "ingress_security_rules" {
    for_each = [80, 443]
    content {
      description = "public web traffic"
      source      = "0.0.0.0/0"
      protocol    = "6"
      tcp_options {
        min = ingress_security_rules.value
        max = ingress_security_rules.value
      }
    }
  }

  ingress_security_rules {
    description = "path MTU discovery"
    source      = "0.0.0.0/0"
    protocol    = "1"
    icmp_options {
      type = 3
      code = 4
    }
  }

  egress_security_rules {
    description = "node ports"
    destination = oci_core_subnet.workers.cidr_block
    protocol    = "6"
    tcp_options {
      min = 30000
      max = 32767
    }
  }

  egress_security_rules {
    description = "kube-proxy health checks"
    destination = oci_core_subnet.workers.cidr_block
    protocol    = "6"
    tcp_options {
      min = 10256
      max = 10256
    }
  }
}

resource "oci_core_subnet" "workers" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.main.id
  cidr_block                 = "10.0.4.0/22"
  display_name               = "workers"
  dns_label                  = "workers"
  prohibit_public_ip_on_vnic = true
  prohibit_internet_ingress  = true
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.empty.id]
}

# Pods get VCN addresses, which nodes reserve in blocks, so this is much larger
# than the expected number of pods.
resource "oci_core_subnet" "pods" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.main.id
  cidr_block                 = "10.0.64.0/18"
  display_name               = "pods"
  dns_label                  = "pods"
  prohibit_public_ip_on_vnic = true
  prohibit_internet_ingress  = true
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.empty.id]
}
