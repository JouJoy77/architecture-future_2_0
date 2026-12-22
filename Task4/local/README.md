# Локальная проверка жизненного цикла ВМ

Отдельный корневой модуль для Windows, Terraform 1.11.4, PowerShell 7 и VirtualBox 7.2.10. Он не использует облачные ключи и не меняет состояние основного проекта.

Встроенный ресурс `terraform_data.vm` вызывает [vm.ps1](vm.ps1) через `local-exec`. Скрипт создаёт ВМ, динамический VDI и сетевой адаптер NAT, затем запускает гостевую ОС без графического окна. В плане одна управляемая запись, потому что операции VirtualBox объединены в одном скрипте. Сеть VirtualBox не воспроизводит VPC, группы безопасности и управляемый NAT облака.

## Результат запуска

При `terraform apply lab.tfplan` создан один ресурс. Скриншот сделан в терминале xterm.js, который получал вывод работающего процесса Terraform.

![Применение локального плана](local-apply.png)

Через `VBoxManage showvminfo` проверены состояние `running`, 2 vCPU, 2048 МБ и NAT `10.77.0.0/24`. ВМ загружена с Live ISO, диск 20 ГБ подключён отдельно. Установка ОС на диск не выполнялась.

![Экран гостевой системы после загрузки](alpine.png)

Повторный `terraform plan -detailed-exitcode` вернул 0. У `terraform_data` нет самостоятельного опроса VirtualBox для поиска изменений, поэтому дополнительно проверены параметры и экран гостевой системы. После `terraform destroy` удалена одна запись, список состояния пуст. Отсутствие тестовой ВМ в списке зарегистрированных машин и её каталога проверено отдельно.

## Повторить эксперимент

Нужны установленный VirtualBox 7.2, `pwsh` в PATH, свободные ресурсы хоста и [Alpine Linux 3.24.3 virt x86_64](https://dl-cdn.alpinelinux.org/alpine/v3.24/releases/x86_64/alpine-virt-3.24.3-x86_64.iso). Модуль проверяет [SHA-256 образа](https://dl-cdn.alpinelinux.org/alpine/v3.24/releases/x86_64/alpine-virt-3.24.3-x86_64.iso.sha256). Выполняйте команды из этой папки в отдельном рабочем каталоге с запасом дискового пространства. Укажите фактические пути.

```powershell
$env:TF_VAR_vbox_path = 'D:/VirtualBox/VBoxManage.exe'
$env:TF_VAR_iso_path = 'D:/iso/alpine-virt-3.24.3-x86_64.iso'
terraform init
terraform validate
terraform plan '-out=lab.tfplan'
terraform apply lab.tfplan
$vm = terraform output -json virtualbox_lab | ConvertFrom-Json
& $env:TF_VAR_vbox_path showvminfo $vm.name
terraform plan -detailed-exitcode
terraform destroy
terraform state list
```

Не перемещайте рабочий каталог до очистки и не подключайте к стенду сторонние диски. Скрипт сверяет UUID, имя и каталог ВМ перед отключением и удалением. При прерывании процесса проверьте состояние в VirtualBox до повторного запуска.
