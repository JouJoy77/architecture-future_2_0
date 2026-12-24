# Отдельный state. В этой конфигурации нет облачного провайдера.
terraform {
  required_version = ">= 1.9, < 2.0"
}

variable "iso_path" {
  description = "Абсолютный путь к проверенному alpine-virt-3.24.3-x86_64.iso."
  type        = string
  validation {
    condition     = try(filesha256(var.iso_path) == "cdc1bc0efc64d8d611bf3733f54868172a545888dfd726f518bf279bcb0ff1af", false)
    error_message = "Нет файла Alpine Linux или его SHA-256 не совпадает."
  }
}

variable "vbox_path" {
  description = "Абсолютный путь к VBoxManage.exe версии 7.2."
  type        = string
  validation {
    condition     = fileexists(var.vbox_path)
    error_message = "Укажите путь к установленному VBoxManage.exe."
  }
}

locals {
  spec = {
    binary  = abspath(var.vbox_path)
    iso     = abspath(var.iso_path)
    home    = abspath("${path.root}/.vm")
    cpu     = 2
    ram_mb  = 2048
    disk_mb = 20480
    subnet  = "10.77.0.0/24"
  }
}

resource "terraform_data" "vm" {
  input            = local.spec
  triggers_replace = [local.spec, filesha256("${path.module}/vm.ps1")]

  provisioner "local-exec" {
    interpreter = ["pwsh", "-NoProfile", "-File", "${path.module}/vm.ps1"]
    command     = "create"
    environment = {
      VM_SPEC = jsonencode(self.input)
      VM_ID   = self.id
    }
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["pwsh", "-NoProfile", "-File", "${path.module}/vm.ps1"]
    command     = "destroy"
    environment = {
      VM_SPEC = jsonencode(self.input)
      VM_ID   = self.id
    }
  }
}

output "virtualbox_lab" {
  value = {
    name    = "future-lab-${terraform_data.vm.id}"
    cpu     = local.spec.cpu
    ram_mb  = local.spec.ram_mb
    disk_mb = local.spec.disk_mb
    nat     = local.spec.subnet
    boot    = "Alpine Linux 3.24.3 live ISO"
  }
}
