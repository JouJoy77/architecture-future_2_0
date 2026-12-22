# Ни один из этих прогонов не обращается к API облака.
mock_provider "yandex" {
  mock_data "yandex_compute_image" {
    defaults = {
      id = "fd800000000000000001"
    }
  }
}

run "single_private_worker" {
  command = apply

  assert {
    condition = (
      length(output.workers) == 1 &&
      length(yandex_compute_disk.boot) == 1 &&
      output.image_id == "fd800000000000000001" &&
      yandex_compute_instance.worker["worker-01"].platform_id == "standard-v3" &&
      yandex_compute_instance.worker["worker-01"].resources[0].core_fraction == 20 &&
      yandex_compute_instance.worker["worker-01"].resources[0].cores == 2 &&
      yandex_compute_instance.worker["worker-01"].resources[0].memory == 2 &&
      yandex_compute_disk.boot["worker-01"].type == "network-hdd" &&
      yandex_compute_disk.boot["worker-01"].size == 20 &&
      yandex_vpc_subnet.private.zone == "ru-central1-a" &&
      one(yandex_vpc_subnet.private.v4_cidr_blocks) == "10.77.0.0/24" &&
      length(yandex_vpc_gateway.outbound.shared_egress_gateway) == 1
    )
    error_message = "Профиль по умолчанию должен создавать одну ВМ 2/2 и диск 20 ГБ."
  }

  assert {
    condition = (
      yandex_vpc_subnet.private.network_id == output.network_id &&
      yandex_vpc_subnet.private.route_table_id == yandex_vpc_route_table.private.id &&
      yandex_vpc_route_table.private.network_id == output.network_id &&
      one(yandex_vpc_route_table.private.static_route).gateway_id == output.nat_gateway_id &&
      one(yandex_vpc_route_table.private.static_route).destination_prefix == "0.0.0.0/0" &&
      yandex_vpc_security_group.worker.network_id == output.network_id
    )
    error_message = "Подсеть должна использовать маршрут по умолчанию через общий NAT."
  }

  assert {
    condition = (
      length(yandex_vpc_security_group.worker.ingress) == 0 &&
      length(yandex_vpc_security_group.worker.egress) == 4 &&
      toset([for r in yandex_vpc_security_group.worker.egress : "${r.protocol}:${r.port}:${one(r.v4_cidr_blocks)}"]) ==
      toset(["TCP:443:0.0.0.0/0", "TCP:80:169.254.169.254/32", "UDP:53:10.77.0.2/32", "TCP:53:10.77.0.2/32"])
    )
    error_message = "Вход снаружи запрещён. Разрешены только HTTPS, служебный DNS и метаданные."
  }

  assert {
    condition = (
      yamldecode(yandex_compute_instance.worker["worker-01"].metadata["user-data"]).ssh_pwauth == false &&
      yamldecode(yandex_compute_instance.worker["worker-01"].metadata["user-data"]).disable_root == true &&
      strcontains(yandex_compute_instance.worker["worker-01"].metadata["user-data"], "FUTURE_LAB_HTTPS_OK") &&
      strcontains(yandex_compute_instance.worker["worker-01"].metadata["user-data"], "FUTURE_LAB_HTTPS_FAILED") &&
      strcontains(yamldecode(yandex_compute_instance.worker["worker-01"].metadata["user-data"]).runcmd[0][2], "\nPY\nthen")
    )
    error_message = "Проверьте параметры cloud-init и формат команды самопроверки."
  }
}

run "scale_to_three" {
  command = apply
  variables {
    worker_count = 3
    vcpu         = 4
    memory_gb    = 8
    disk_gb      = 40
    zone         = "ru-central1-b"
    image_id     = "fd800000000000000002"
    subnet_cidr  = "10.81.0.0/24"
  }

  assert {
    condition = (
      length(output.workers) == 3 &&
      length(yandex_compute_disk.boot) == 3 &&
      length(data.yandex_compute_image.ubuntu) == 0 &&
      output.image_id == var.image_id &&
      length([for rule in yandex_vpc_security_group.worker.egress : rule if rule.port == 53 && one(rule.v4_cidr_blocks) == "10.81.0.2/32"]) == 2
    )
    error_message = "Число дисков, закреплённый образ или адрес DNS не соответствуют входным параметрам."
  }

  assert {
    condition = alltrue([for k, vm in yandex_compute_instance.worker :
      vm.zone == "ru-central1-b" &&
      vm.zone == yandex_vpc_subnet.private.zone &&
      vm.resources[0].cores == 4 &&
      vm.resources[0].memory == 8 &&
      yandex_compute_disk.boot[k].size == 40 &&
      yandex_compute_disk.boot[k].image_id == var.image_id &&
      vm.zone == yandex_compute_disk.boot[k].zone &&
      vm.boot_disk[0].disk_id == yandex_compute_disk.boot[k].id &&
      !vm.boot_disk[0].auto_delete &&
      !vm.network_interface[0].nat &&
      vm.network_interface[0].subnet_id == output.subnet_id &&
      one(vm.network_interface[0].security_group_ids) == output.security_group_id
    ])
    error_message = "Каждой ВМ нужны собственный диск, закрытый интерфейс и общая группа безопасности."
  }
}

run "reject_public_subnet" {
  command = plan
  variables { subnet_cidr = "203.0.113.0/24" }
  expect_failures = [var.subnet_cidr]
}

run "reject_host_bits" {
  command = plan
  variables { subnet_cidr = "10.77.0.12/24" }
  expect_failures = [var.subnet_cidr]
}

run "reject_tiny_disk" {
  command = plan
  variables { disk_gb = 5 }
  expect_failures = [var.disk_gb]
}

run "limit_lab_size" {
  command = plan
  variables { worker_count = 4 }
  expect_failures = [var.worker_count]
}

run "reject_wrong_zone" {
  command = plan
  variables { zone = "invalid" }
  expect_failures = [var.zone]
}

run "reject_bad_prefix" {
  command = plan
  variables { prefix = "A_test" }
  expect_failures = [var.prefix]
}

run "reject_wrong_cpu_count" {
  command = plan
  variables { vcpu = 3 }
  expect_failures = [var.vcpu]
}

run "reject_wrong_memory" {
  command = plan
  variables { memory_gb = 0 }
  expect_failures = [var.memory_gb]
}

run "reject_bad_image_id" {
  command = plan
  variables { image_id = "ubuntu-latest" }
  expect_failures = [var.image_id]
}
