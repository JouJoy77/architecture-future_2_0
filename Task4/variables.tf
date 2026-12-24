variable "prefix" {
  description = "Префикс имён ресурсов в учебном каталоге."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,28}[a-z0-9]$", var.prefix))
    error_message = "Префикс должен содержать 3–30 строчных латинских букв, цифр или дефисов, начинаться с буквы и не заканчиваться дефисом."
  }
}

variable "zone" {
  description = "Зона для подсети, ВМ и загрузочных дисков."
  type        = string
  nullable    = false
  validation {
    condition     = contains(["ru-central1-a", "ru-central1-b", "ru-central1-d"], var.zone)
    error_message = "Выберите зону ru-central1-a, ru-central1-b или ru-central1-d."
  }
}

variable "subnet_cidr" {
  description = "Сетевой адрес частной подсети /24 внутри 10.0.0.0/8."
  type        = string
  nullable    = false
  validation {
    condition     = try(cidrsubnet(var.subnet_cidr, 0, 0) == var.subnet_cidr && startswith(var.subnet_cidr, "10.") && endswith(var.subnet_cidr, "/24"), false)
    error_message = "Укажите адрес сети вида 10.77.0.0/24 без выставленных битов хоста."
  }
}

variable "worker_count" {
  description = "Число узлов. Для ограничения расходов на учебный стенд допускаются 1–3."
  type        = number
  nullable    = false
  validation {
    condition     = contains([1, 2, 3], var.worker_count)
    error_message = "Допускаются один, два или три узла."
  }
}

variable "vcpu" {
  description = "Ядра standard-v3 с гарантированной долей 20%."
  type        = number
  nullable    = false
  validation {
    condition     = contains([2, 4], var.vcpu)
    error_message = "В этом профиле используются 2 или 4 vCPU."
  }
}

variable "memory_gb" {
  description = "Память на ВМ в ГБ."
  type        = number
  nullable    = false
  validation {
    condition     = contains([2, 4, 8], var.memory_gb)
    error_message = "Для стенда предусмотрено 2, 4 или 8 ГБ памяти."
  }
}

variable "disk_gb" {
  description = "Размер отдельного загрузочного сетевого диска каждой ВМ в ГБ."
  type        = number
  nullable    = false
  validation {
    condition     = floor(var.disk_gb) == var.disk_gb && var.disk_gb >= 20 && var.disk_gb <= 100
    error_message = "Размер диска должен быть целым числом от 20 до 100 ГБ."
  }
}

variable "image_id" {
  description = "Зафиксированный ID согласованного Ubuntu-образа. null выбирает актуальный образ семейства при планировании."
  type        = string
  default     = null
  validation {
    condition     = var.image_id == null || can(regex("^[a-z0-9]{20}$", var.image_id))
    error_message = "Укажите ID образа из 20 строчных латинских букв и цифр или null."
  }
}
