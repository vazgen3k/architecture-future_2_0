output "network_id" {
  description = "Created VPC network ID"
  value       = yandex_vpc_network.main.id
}

output "public_subnet_id" {
  description = "Public subnet ID"
  value       = yandex_vpc_subnet.public.id
}

output "private_subnet_id" {
  description = "Private subnet ID"
  value       = yandex_vpc_subnet.private.id
}

output "bastion_public_ip" {
  description = "Public IP address of Bastion"
  value       = yandex_compute_instance.bastion.network_interface[0].nat_ip_address
}

output "bastion_ssh_command" {
  description = "SSH command for connecting to Bastion"
  value       = "ssh -i terraform_ssh_key ${var.ssh_user}@${yandex_compute_instance.bastion.network_interface[0].nat_ip_address}"
}

output "application_private_ip" {
  description = "Application VM private IP"
  value       = yandex_compute_instance.application.network_interface[0].ip_address
}

output "data_platform_private_ip" {
  description = "Data Platform VM private IP"
  value       = yandex_compute_instance.data_platform.network_interface[0].ip_address
}

output "database_private_ip" {
  description = "Database VM private IP"
  value       = yandex_compute_instance.database.network_interface[0].ip_address
}
