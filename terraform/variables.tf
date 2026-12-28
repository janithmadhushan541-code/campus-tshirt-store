variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "location" {
  description = "Azure resource location"
  type        = string
  default     = "indiasouthcentral"
}

variable "vm_size" {
  description = "Azure virtual machine size"
  type        = string
  default     = "Standard_B2s"
}

variable "ssh_public_key_path" {
  description = "SSH public key location"
  type        = string
  default     = "~/.ssh/campus_azure.pub"
}

variable "ssh_source_ip" {
  description = "Trusted public IP address with CIDR"
  type        = string
}

variable "university_ssh_source_ip" {
  description = "University Jenkins public IP address with CIDR"
  type        = string
}