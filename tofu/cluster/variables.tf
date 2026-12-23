variable "compartment_ocid" {
  description = "Compartment for everything in this root. Output of tofu/bootstrap."
  type        = string
}

variable "region" {
  type    = string
  default = "us-ashburn-1"
}

variable "api_allowed_cidrs" {
  description = "CIDRs that can reach the public Kubernetes API endpoint."
  type        = set(string)
  default     = ["0.0.0.0/0"]
}

variable "kubernetes_version" {
  description = "Control plane and system node version. OKE upgrades one minor version at a time."
  type        = string
  default     = "v1.37.1"
}

variable "system_node_image_name" {
  description = "OKE node image. Its OKE-x.y.z part must match kubernetes_version."
  type        = string
  default     = "Oracle-Linux-9.8-2026.11.20-0-OKE-1.37.1-2322"
}

variable "system_node_shape" {
  type    = string
  default = "VM.Standard.E5.Flex"
}

variable "system_node_ocpus" {
  description = "OCPUs per node. This also limits pods per node: see system_node_max_pods."
  type        = number
  default     = 2
}

variable "system_node_memory_gbs" {
  type    = number
  default = 16
}

variable "system_node_count" {
  description = "Spread evenly over the availability domains."
  type        = number
  default     = 3
}

variable "system_node_max_pods" {
  description = "At most 31 for each VNIC after the first. A node gets one VNIC per OCPU, with a minimum of two."
  type        = number
  default     = 31
}
