variable "tenancy_ocid" {
  description = "OCID of the tenancy to create the compartment in."
  type        = string
}

variable "region" {
  description = "Region for the state bucket. Must be the tenancy's home region, because compartments can only be created there."
  type        = string
  default     = "us-ashburn-1"
}
