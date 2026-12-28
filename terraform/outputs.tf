output "public_ip" {
  description = "Azure VM public IP address"
  value       = azurerm_public_ip.main.ip_address
}

output "ssh_command" {
  description = "Command to connect to Azure VM"
  value       = "ssh -i ~/.ssh/campus_azure azureuser@${azurerm_public_ip.main.ip_address}"
}

output "resource_group" {
  value = azurerm_resource_group.main.name
}

output "website_url" {
  value = "http://${azurerm_public_ip.main.ip_address}"
}