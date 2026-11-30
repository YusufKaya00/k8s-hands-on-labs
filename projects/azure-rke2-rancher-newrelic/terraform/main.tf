terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }

  # ---------------------------------------------------------
  # AZURE CLOUD PRATIGI (Opsiyonel Remote State):
  # Azure Portal'dan Storage Account + "tfstate" container actiktan sonra
  # asagidaki yorum satirlarini kaldirip "terraform init -migrate-state" calistir.
  # ---------------------------------------------------------
  # backend "azurerm" {
  #   resource_group_name  = "rg-tfstate-shared"
  #   storage_account_name = "sttfstateysf2026"
  #   container_name       = "tfstate"
  #   key                  = "rke2-rancher-newrelic.tfstate"
  # }
}

provider "azurerm" {
  features {}
}

# ---------------------------------------------------------
# Degiskenler
# ---------------------------------------------------------
variable "location" {
  description = "Azure bolgesi (Ogrenci kotasi icin denmarkeast/swedencentral)"
  type        = string
  default     = "denmarkeast"
}

variable "project_name" {
  description = "Kaynak adlarinda kullanilacak kisa onek"
  type        = string
  default     = "rke2nr"
}

variable "admin_username" {
  description = "VM SSH kullanici adi"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key_path" {
  description = "Yerel SSH public key yolu (id_ed25519.pub veya id_rsa.pub)"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "allowed_admin_cidr" {
  description = "SSH (22) ve K8s API (6443) icin izinli IP blogu (ornek: kendi IP'n/32)"
  type        = string
  default     = "*"
}

locals {
  common_tags = {
    Project     = "azure-rke2-rancher-newrelic"
    Environment = "lab"
    ManagedBy   = "Terraform"
  }
}

# ---------------------------------------------------------
# 1. Resource Group & Ag Topolojisi (VNet + 2 Subnet)
# ---------------------------------------------------------
resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.project_name}"
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-${var.project_name}"
  address_space       = ["10.40.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.common_tags
}

resource "azurerm_subnet" "master" {
  name                 = "snet-master"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.40.1.0/24"]
}

resource "azurerm_subnet" "worker" {
  name                 = "snet-worker"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.40.2.0/24"]
}

# ---------------------------------------------------------
# 2. Subnet Seviyesinde NSG Kurallari (Azure Best Practice)
# ---------------------------------------------------------
resource "azurerm_network_security_group" "master" {
  name                = "nsg-master"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.common_tags

  security_rule {
    name                       = "Allow-SSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.allowed_admin_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-HTTP-HTTPS"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-K8s-API"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "6443"
    source_address_prefix      = var.allowed_admin_cidr
    destination_address_prefix = "*"
  }

  # RKE2 worker kayit portu (9345) yalnizca VNet icinden acik
  security_rule {
    name                       = "Allow-RKE2-Join-Internal"
    priority                   = 130
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "9345"
    source_address_prefix      = "10.40.0.0/16"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "worker" {
  name                = "nsg-worker"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.common_tags

  security_rule {
    name                       = "Allow-SSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.allowed_admin_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-HTTP-HTTPS"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "master" {
  subnet_id                 = azurerm_subnet.master.id
  network_security_group_id = azurerm_network_security_group.master.id
}

resource "azurerm_subnet_network_security_group_association" "worker" {
  subnet_id                 = azurerm_subnet.worker.id
  network_security_group_id = azurerm_network_security_group.worker.id
}

# ---------------------------------------------------------
# 3. Public IP ve NIC (Toplam 2 / 3 Public IP — NAT Gateway yok)
# ---------------------------------------------------------
resource "azurerm_public_ip" "master" {
  name                = "pip-master"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_public_ip" "worker" {
  name                = "pip-worker"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_network_interface" "master" {
  name                = "nic-master"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.master.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.40.1.4"
    public_ip_address_id          = azurerm_public_ip.master.id
  }
}

resource "azurerm_network_interface" "worker" {
  name                = "nic-worker"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.worker.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.40.2.4"
    public_ip_address_id          = azurerm_public_ip.worker.id
  }
}

# ---------------------------------------------------------
# 4. Sanal Makineler (4 / 6 vCPU — Ubuntu 24.04 LTS)
# ---------------------------------------------------------
resource "azurerm_linux_virtual_machine" "master" {
  name                = "vm-master"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  size                = "Standard_B2s_v2" # 2 vCPU / 8 GB RAM (RKE2 + cert-manager + Rancher)
  admin_username      = var.admin_username
  network_interface_ids = [
    azurerm_network_interface.master.id,
  ]
  tags = merge(local.common_tags, { Role = "control-plane" })

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 40
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

resource "azurerm_linux_virtual_machine" "worker" {
  name                = "vm-worker"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  size                = "Standard_B2s" # 2 vCPU / 4 GB RAM (App + New Relic Agent)
  admin_username      = var.admin_username
  network_interface_ids = [
    azurerm_network_interface.worker.id,
  ]
  tags = merge(local.common_tags, { Role = "worker-app" })

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

# ---------------------------------------------------------
# 5. Ansible Inventory Uretimi
# ---------------------------------------------------------
resource "local_file" "ansible_inventory" {
  filename = "${path.module}/../ansible/inventory.ini"
  content  = <<-EOT
    [masters]
    vm-master ansible_host=${azurerm_public_ip.master.ip_address} private_ip=${azurerm_network_interface.master.private_ip_address}

    [workers]
    vm-worker ansible_host=${azurerm_public_ip.worker.ip_address} private_ip=${azurerm_network_interface.worker.private_ip_address}

    [all:vars]
    ansible_user=${var.admin_username}
    ansible_ssh_common_args='-o StrictHostKeyChecking=no'
    rancher_hostname=rancher.${azurerm_public_ip.master.ip_address}.nip.io
    app_hostname=app.${azurerm_public_ip.worker.ip_address}.nip.io
  EOT
}

# ---------------------------------------------------------
# Ciktilar
# ---------------------------------------------------------
output "resource_group_name" {
  value = azurerm_resource_group.rg.name
}

output "master_public_ip" {
  value = azurerm_public_ip.master.ip_address
}

output "worker_public_ip" {
  value = azurerm_public_ip.worker.ip_address
}

output "rancher_url" {
  value = "https://rancher.${azurerm_public_ip.master.ip_address}.nip.io"
}

output "app_url" {
  value = "http://app.${azurerm_public_ip.worker.ip_address}.nip.io"
}
