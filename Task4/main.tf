terraform {
  required_version = ">= 1.9, < 2.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "0.269.0"
    }
  }
}

# Токен, облако и каталог провайдер получает из окружения.
provider "yandex" {
  zone = var.zone
}

locals {
  labels = {
    project = var.prefix
    purpose = "reporting-lab"
  }
  workers = toset([for n in range(1, var.worker_count + 1) : format("worker-%02d", n)])
  dns     = "${cidrhost(var.subnet_cidr, 2)}/32"
}

resource "yandex_vpc_network" "reporting" {
  name   = "${var.prefix}-net"
  labels = local.labels
}

resource "yandex_vpc_gateway" "outbound" {
  name   = "${var.prefix}-nat"
  labels = local.labels
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "private" {
  name       = "${var.prefix}-routes"
  network_id = yandex_vpc_network.reporting.id
  labels     = local.labels

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.outbound.id
  }
}

resource "yandex_vpc_subnet" "private" {
  name           = "${var.prefix}-subnet"
  network_id     = yandex_vpc_network.reporting.id
  zone           = var.zone
  v4_cidr_blocks = [var.subnet_cidr]
  route_table_id = yandex_vpc_route_table.private.id
  labels         = local.labels
}

# У стенда нет входящих соединений. Служебные адреса не выводим через NAT.
resource "yandex_vpc_security_group" "worker" {
  name       = "${var.prefix}-sg"
  network_id = yandex_vpc_network.reporting.id
  labels     = local.labels

  egress {
    description    = "HTTPS via managed NAT"
    protocol       = "TCP"
    port           = 443
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    description    = "Subnet resolver"
    protocol       = "UDP"
    port           = 53
    v4_cidr_blocks = [local.dns]
  }
  egress {
    description    = "DNS over TCP"
    protocol       = "TCP"
    port           = 53
    v4_cidr_blocks = [local.dns]
  }
  egress {
    description    = "Instance metadata for cloud-init"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["169.254.169.254/32"]
  }
}

data "yandex_compute_image" "ubuntu" {
  count     = var.image_id == null ? 1 : 0
  folder_id = "standard-images"
  family    = "ubuntu-2404-lts-oslogin"
}

resource "yandex_compute_disk" "boot" {
  for_each = local.workers
  name     = "${var.prefix}-${each.key}-boot"
  labels   = local.labels
  zone     = var.zone
  type     = "network-hdd"
  size     = var.disk_gb
  image_id = var.image_id != null ? var.image_id : data.yandex_compute_image.ubuntu[0].id
}

resource "yandex_compute_instance" "worker" {
  for_each    = local.workers
  name        = "${var.prefix}-${each.key}"
  labels      = local.labels
  zone        = var.zone
  platform_id = "standard-v3"

  resources {
    cores         = var.vcpu
    core_fraction = 20
    memory        = var.memory_gb
  }

  boot_disk {
    disk_id     = yandex_compute_disk.boot[each.key].id
    auto_delete = false
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    security_group_ids = [yandex_vpc_security_group.worker.id]
    nat                = false
  }

  # Проверка наружного HTTPS без доступа к ВМ по SSH и без рабочих данных.
  metadata = {
    user-data = "#cloud-config\n${yamlencode({
      disable_root = true
      ssh_pwauth   = false
      runcmd = [
        ["sh", "-c", <<-SCRIPT
          if python3 - <<'PY'
          import time
          import urllib.request
          for _ in range(6):
              try:
                  with urllib.request.urlopen("https://example.com/", timeout=5) as response:
                      if response.status == 200:
                          break
              except OSError:
                  pass
              time.sleep(5)
          else:
              raise SystemExit(1)
          PY
          then
            echo 'FUTURE_LAB_HTTPS_OK' > /dev/ttyS0
          else
            echo 'FUTURE_LAB_HTTPS_FAILED' > /dev/ttyS0
          fi
        SCRIPT
        ]
      ]
    })}"
  }
}
