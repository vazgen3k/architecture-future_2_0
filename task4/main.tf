locals {
  ssh_public_key = file(var.ssh_public_key_path)

  common_labels = {
    project     = var.project_name
    environment = "education"
    managed_by  = "terraform"
  }
}

data "yandex_compute_image" "ubuntu" {
  family    = "ubuntu-2204-lts"
  folder_id = "standard-images"
}

resource "yandex_vpc_network" "main" {
  name        = "${var.project_name}-network"
  description = "Network for Future 2.0 architecture"

  labels = local.common_labels
}

resource "yandex_vpc_gateway" "nat" {
  name        = "${var.project_name}-nat-gateway"
  description = "NAT gateway for private subnet"

  shared_egress_gateway {}

  labels = local.common_labels
}

resource "yandex_vpc_route_table" "private" {
  name       = "${var.project_name}-private-route-table"
  network_id = yandex_vpc_network.main.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat.id
  }

  labels = local.common_labels
}

resource "yandex_vpc_subnet" "public" {
  name           = "${var.project_name}-public-subnet"
  description    = "Public subnet for Bastion"
  zone           = var.zone
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["10.20.1.0/24"]

  labels = local.common_labels
}

resource "yandex_vpc_subnet" "private" {
  name           = "${var.project_name}-private-subnet"
  description    = "Private subnet for application, data and database VMs"
  zone           = var.zone
  network_id     = yandex_vpc_network.main.id
  route_table_id = yandex_vpc_route_table.private.id
  v4_cidr_blocks = ["10.20.2.0/24"]

  labels = local.common_labels
}

resource "yandex_vpc_security_group" "main" {
  name        = "${var.project_name}-security-group"
  description = "Security rules for Future 2.0 infrastructure"
  network_id  = yandex_vpc_network.main.id

  ingress {
    protocol       = "TCP"
    description    = "SSH from internet to Bastion"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol       = "ANY"
    description    = "Internal traffic"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["10.20.0.0/16"]
  }

  ingress {
    protocol       = "TCP"
    description    = "Application HTTP"
    port           = 80
    v4_cidr_blocks = ["10.20.0.0/16"]
  }

  ingress {
    protocol       = "TCP"
    description    = "Application HTTPS"
    port           = 443
    v4_cidr_blocks = ["10.20.0.0/16"]
  }

  ingress {
    protocol       = "TCP"
    description    = "PostgreSQL from internal network"
    port           = 5432
    v4_cidr_blocks = ["10.20.0.0/16"]
  }

  ingress {
    protocol       = "TCP"
    description    = "Kafka from internal network"
    port           = 9092
    v4_cidr_blocks = ["10.20.0.0/16"]
  }

  ingress {
    protocol       = "TCP"
    description    = "BI from internal network"
    port           = 8088
    v4_cidr_blocks = ["10.20.0.0/16"]
  }

  egress {
    protocol       = "ANY"
    description    = "Allow outbound traffic"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  labels = local.common_labels
}

resource "yandex_compute_instance" "bastion" {
  name        = "${var.project_name}-bastion"
  hostname    = "bastion"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.public.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.main.id]
    ip_address         = "10.20.1.10"
  }

  metadata = {
    user-data = <<-CLOUD_CONFIG
      #cloud-config
      users:
        - name: ${var.ssh_user}
          groups: sudo
          shell: /bin/bash
          sudo: ALL=(ALL) NOPASSWD:ALL
          ssh_authorized_keys:
            - ${local.ssh_public_key}
      package_update: false
      packages:
        - curl
    CLOUD_CONFIG
  }

  labels = local.common_labels
}

resource "yandex_compute_instance" "application" {
  name        = "${var.project_name}-application"
  hostname    = "application"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.main.id]
    ip_address         = "10.20.2.10"
  }

  metadata = {
    user-data = <<-CLOUD_CONFIG
      #cloud-config
      users:
        - name: ${var.ssh_user}
          groups: sudo
          shell: /bin/bash
          sudo: ALL=(ALL) NOPASSWD:ALL
          ssh_authorized_keys:
            - ${local.ssh_public_key}
      package_update: false
      packages:
        - curl
        - docker.io
      runcmd:
        - systemctl enable docker
        - systemctl start docker
    CLOUD_CONFIG
  }

  labels = merge(local.common_labels, {
    role = "application"
  })
}

resource "yandex_compute_instance" "data_platform" {
  name        = "${var.project_name}-data-platform"
  hostname    = "data-platform"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 15
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.main.id]
    ip_address         = "10.20.2.20"
  }

  metadata = {
    user-data = <<-CLOUD_CONFIG
      #cloud-config
      users:
        - name: ${var.ssh_user}
          groups: sudo
          shell: /bin/bash
          sudo: ALL=(ALL) NOPASSWD:ALL
          ssh_authorized_keys:
            - ${local.ssh_public_key}
      package_update: false
      packages:
        - curl
        - docker.io
      runcmd:
        - systemctl enable docker
        - systemctl start docker
    CLOUD_CONFIG
  }

  labels = merge(local.common_labels, {
    role = "data-platform"
  })
}

resource "yandex_compute_instance" "database" {
  name        = "${var.project_name}-database"
  hostname    = "database"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 15
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.main.id]
    ip_address         = "10.20.2.30"
  }

  metadata = {
    user-data = <<-CLOUD_CONFIG
      #cloud-config
      users:
        - name: ${var.ssh_user}
          groups: sudo
          shell: /bin/bash
          sudo: ALL=(ALL) NOPASSWD:ALL
          ssh_authorized_keys:
            - ${local.ssh_public_key}
      package_update: false
      packages:
        - curl
        - postgresql
      runcmd:
        - systemctl enable postgresql
        - systemctl start postgresql
    CLOUD_CONFIG
  }

  labels = merge(local.common_labels, {
    role = "database"
  })
}
