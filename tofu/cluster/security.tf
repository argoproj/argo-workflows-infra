# Rules follow Oracle's list for VCN-native pod networking:
# https://docs.oracle.com/en-us/iaas/Content/ContEng/Concepts/contengnetworkconfig.htm

resource "oci_core_network_security_group" "main" {
  for_each = toset(["api", "workers", "pods"])

  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = each.key
}

locals {
  # `peer` is the source of an ingress rule or the destination of an egress
  # rule: an NSG name, "oracle-services" or a CIDR. Leaving out `protocol`
  # allows everything. "path-mtu" is ICMP type 3 code 4. `port_max` makes `port`
  # the start of a range.
  security_rules = merge(
    {
      for cidr in var.api_allowed_cidrs :
      "api-in-kubectl-${cidr}" => { nsg = "api", direction = "INGRESS", peer = cidr, protocol = "tcp", port = 6443 }
    },
    {
      api-in-path-mtu        = { nsg = "api", direction = "INGRESS", peer = "0.0.0.0/0", protocol = "path-mtu" }
      api-in-workers-kube    = { nsg = "api", direction = "INGRESS", peer = "workers", protocol = "tcp", port = 6443 }
      api-in-workers-control = { nsg = "api", direction = "INGRESS", peer = "workers", protocol = "tcp", port = 12250 }
      api-in-pods-kube       = { nsg = "api", direction = "INGRESS", peer = "pods", protocol = "tcp", port = 6443 }
      api-in-pods-control    = { nsg = "api", direction = "INGRESS", peer = "pods", protocol = "tcp", port = 12250 }
      api-out-services       = { nsg = "api", direction = "EGRESS", peer = "oracle-services", protocol = "tcp", port = 443 }
      api-out-services-mtu   = { nsg = "api", direction = "EGRESS", peer = "oracle-services", protocol = "path-mtu" }
      api-out-kubelet        = { nsg = "api", direction = "EGRESS", peer = "workers", protocol = "tcp", port = 10250 }
      api-out-workers-icmp   = { nsg = "api", direction = "EGRESS", peer = "workers", protocol = "icmp" }
      api-out-pods           = { nsg = "api", direction = "EGRESS", peer = "pods" }

      workers-in-workers  = { nsg = "workers", direction = "INGRESS", peer = "workers" }
      workers-in-pods     = { nsg = "workers", direction = "INGRESS", peer = "pods" }
      workers-in-api      = { nsg = "workers", direction = "INGRESS", peer = "api" }
      workers-in-path-mtu = { nsg = "workers", direction = "INGRESS", peer = "0.0.0.0/0", protocol = "path-mtu" }
      workers-in-lb       = { nsg = "workers", direction = "INGRESS", peer = oci_core_subnet.lb.cidr_block, protocol = "tcp", port = 30000, port_max = 32767 }
      workers-in-lb-check = { nsg = "workers", direction = "INGRESS", peer = oci_core_subnet.lb.cidr_block, protocol = "tcp", port = 10256 }
      workers-out-all     = { nsg = "workers", direction = "EGRESS", peer = "0.0.0.0/0" }

      pods-in-pods     = { nsg = "pods", direction = "INGRESS", peer = "pods" }
      pods-in-workers  = { nsg = "pods", direction = "INGRESS", peer = "workers" }
      pods-in-api      = { nsg = "pods", direction = "INGRESS", peer = "api" }
      pods-in-path-mtu = { nsg = "pods", direction = "INGRESS", peer = "0.0.0.0/0", protocol = "path-mtu" }
      pods-out-all     = { nsg = "pods", direction = "EGRESS", peer = "0.0.0.0/0" }
    },
  )

  protocol_numbers = { all = "all", icmp = "1", path-mtu = "1", tcp = "6" }

  security_peers = merge(
    { for name, nsg in oci_core_network_security_group.main : name => { id = nsg.id, type = "NETWORK_SECURITY_GROUP" } },
    { oracle-services = { id = local.oracle_services.cidr_block, type = "SERVICE_CIDR_BLOCK" } },
  )

  security_rules_resolved = {
    for name, rule in local.security_rules : name => {
      nsg       = rule.nsg
      direction = rule.direction
      protocol  = try(rule.protocol, "all")
      port      = try(rule.port, null)
      port_max  = try(rule.port_max, rule.port, null)
      peer      = try(local.security_peers[rule.peer], { id = rule.peer, type = "CIDR_BLOCK" })
    }
  }
}

resource "oci_core_network_security_group_security_rule" "main" {
  for_each = local.security_rules_resolved

  network_security_group_id = oci_core_network_security_group.main[each.value.nsg].id
  description               = each.key
  direction                 = each.value.direction
  protocol                  = local.protocol_numbers[each.value.protocol]

  source           = each.value.direction == "INGRESS" ? each.value.peer.id : null
  source_type      = each.value.direction == "INGRESS" ? each.value.peer.type : null
  destination      = each.value.direction == "EGRESS" ? each.value.peer.id : null
  destination_type = each.value.direction == "EGRESS" ? each.value.peer.type : null

  dynamic "tcp_options" {
    for_each = each.value.port[*]
    content {
      destination_port_range {
        min = tcp_options.value
        max = each.value.port_max
      }
    }
  }

  dynamic "icmp_options" {
    for_each = each.value.protocol == "path-mtu" ? [1] : []
    content {
      type = 3
      code = 4
    }
  }
}
