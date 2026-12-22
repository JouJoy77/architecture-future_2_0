output "network_id" {
  description = "ID изолированной сети."
  value       = yandex_vpc_network.reporting.id
}

output "subnet_id" {
  description = "Подсеть узлов отчётности."
  value       = yandex_vpc_subnet.private.id
}

output "nat_gateway_id" {
  description = "Общий шлюз для исходящего трафика."
  value       = yandex_vpc_gateway.outbound.id
}

output "security_group_id" {
  description = "Группа безопасности без входящих правил."
  value       = yandex_vpc_security_group.worker.id
}

output "image_id" {
  description = "ID использованного образа для воспроизводимого повторного запуска."
  value       = yandex_compute_disk.boot["worker-01"].image_id
}

output "workers" {
  description = "Ключи для проверки ВМ, их адресов и дисков."
  value = {
    for name, vm in yandex_compute_instance.worker : name => {
      id         = vm.id
      private_ip = vm.network_interface[0].ip_address
      disk_id    = yandex_compute_disk.boot[name].id
      zone       = vm.zone
      status     = vm.status
    }
  }
}
