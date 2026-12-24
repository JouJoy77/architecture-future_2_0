#Requires -Version 7.2
param([Parameter(Mandatory)][ValidateSet('create', 'destroy')] [string]$Action)
$ErrorActionPreference = 'Stop'
$spec = $env:VM_SPEC | ConvertFrom-Json
$id = ([guid]::Parse($env:VM_ID)).ToString()
$name = "future-lab-$id"
$homeDir = [IO.Path]::GetFullPath($spec.home)
$vmDir = Join-Path $homeDir $name
$diskPath = Join-Path $vmDir 'lab.vdi'
$configPath = Join-Path $vmDir "$name.vbox"
if ($homeDir -ne [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.vm'))) {
    throw 'Unexpected lab directory. Use the original local working directory.'
}

function Invoke-LabVBox {
    $out = & $spec.binary @args
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage $($args[0]) failed ($LASTEXITCODE)" }
    $out
}

function Get-LabInfo {
    $details = Invoke-LabVBox showvminfo $id --machinereadable
    $info = @{}
    foreach ($line in $details) {
        if ($line -match '^([^=]+)=(.*)$') {
            $info[$Matches[1].Trim('"')] = $Matches[2].Trim('"').Replace('\\', '\')
        }
    }
    if ($info.name -ne $name -or $info.UUID -ne $id -or
        [IO.Path]::GetFullPath($info.CfgFile) -ne $configPath) {
        throw 'Virtual machine identity or directory mismatch.'
    }
    return $info
}

function Remove-LabMachine {
    $registered = Invoke-LabVBox list vms
    if (-not ($registered -match [regex]::Escape("{$id}"))) {
        if (Test-Path -LiteralPath $vmDir) { throw 'Unregistered files remain. Inspect the lab directory.' }
        return
    }
    $details = Get-LabInfo
    if ($details.VMState -eq 'running') {
        Invoke-LabVBox controlvm $id poweroff
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 500
            if ((Get-LabInfo).VMState -eq 'poweroff') { break }
        }
    }
    $details = Get-LabInfo
    if ($details.VMState -notin 'poweroff','aborted') { throw 'Unexpected VM state.' }
    foreach ($k in $details.Keys) {
        if ($k -match '-\d+-\d+$' -and $details[$k] -match '\.(vdi|vhdx?|vmdk|qcow2)$' -and
            [IO.Path]::GetFullPath($details[$k]) -ne $diskPath) {
            throw 'Unexpected disk attachment. Refusing to remove this machine.'
        }
    }
    Invoke-LabVBox unregistervm $id --delete
}

if ($Action -eq 'destroy') {
    Remove-LabMachine
    return
}

if (Test-Path -LiteralPath $vmDir) { throw 'The target VM directory already exists.' }
Invoke-LabVBox createvm --name $name --uuid $id --basefolder $homeDir --ostype Linux_64 --register | Out-Null
try {
    Invoke-LabVBox modifyvm $id --cpus $spec.cpu --memory $spec.ram_mb --ioapic on --nic1 nat --natnet1 $spec.subnet --boot1 dvd --boot2 disk
    Invoke-LabVBox storagectl $id --name SATA --add sata --controller IntelAhci --portcount 2
    Invoke-LabVBox createmedium disk --filename $diskPath --size $spec.disk_mb --format VDI --variant Standard | Out-Null
    Invoke-LabVBox storageattach $id --storagectl SATA --port 0 --device 0 --type hdd --medium $diskPath
    Invoke-LabVBox storageattach $id --storagectl SATA --port 1 --device 0 --type dvddrive --medium $spec.iso
    Invoke-LabVBox startvm $id --type headless
    $details = Get-LabInfo
    if ($details.VMState -ne 'running' -or $details.nic1 -ne 'nat' -or
        $details.memory -ne $spec.ram_mb -or $details.cpus -ne $spec.cpu -or
        $details['SATA-0-0'] -ne $diskPath) { throw 'VM verification failed.' }
    Write-Output "VirtualBox: $($details.VMState) | NIC: $($details.nic1) | disk: lab.vdi"
} catch {
    Remove-LabMachine
    throw
}
