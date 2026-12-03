terraform {
  required_version = ">= 1.6.0"

  required_providers {
    multipass = {
      source  = "todoroff/multipass"
      version = "= 2.3.1"
    }
  }
}

provider "multipass" {
  default_image = "24.04"
}

variable "instance_name" {
  description = "Exact name shown by multipass list for the existing Ubuntu lab VM."
  type        = string
}

data "multipass_instance" "devops_lab" {
  name = var.instance_name
}

output "instance_name" {
  value       = var.instance_name
  description = "Existing Multipass instance name."
}

output "instance_state" {
  value       = data.multipass_instance.devops_lab.state
  description = "Current Multipass state."
}

output "instance_ipv4" {
  value       = data.multipass_instance.devops_lab.ipv4
  description = "Current IPv4 addresses assigned to the VM."
}

output "instance_release" {
  value       = data.multipass_instance.devops_lab.release
  description = "Ubuntu release reported by Multipass."
}

output "instance_cpu_count" {
  value       = data.multipass_instance.devops_lab.cpu_count
  description = "Allocated virtual CPU count."
}

output "instance_memory_bytes" {
  value       = data.multipass_instance.devops_lab.memory_total_bytes
  description = "Allocated memory in bytes."
}

output "instance_disk_bytes" {
  value       = data.multipass_instance.devops_lab.disk_total_bytes
  description = "Allocated disk in bytes."
}
