# System Health Check Script - Perfect for demonstrating VS Code debugging
param(
    [string]$ComputerName = $env:COMPUTERNAME,
    [int]$MemoryThresholdGB = 8,
    [int]$DiskThresholdPercent = 85
)

function Get-SystemInfo {
    param([string]$Computer)
    
    Write-Host "Gathering system information for: $Computer" -ForegroundColor Green
    
    # This is where we'll set our first breakpoint
    # Only use -ComputerName if it's actually a remote computer
    if ($Computer -eq $env:COMPUTERNAME -or $Computer -eq "localhost" -or $Computer -eq ".") {
        $osInfo = Get-CimInstance -ClassName Win32_OperatingSystem
        $computerInfo = Get-CimInstance -ClassName Win32_ComputerSystem
    } else {
        $osInfo = Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $Computer
        $computerInfo = Get-CimInstance -ClassName Win32_ComputerSystem -ComputerName $Computer
    }
    
    $systemInfo = @{
        ComputerName = $Computer
        OS = $osInfo.Caption
        Version = $osInfo.Version
        TotalRAM_GB = [Math]::Round($computerInfo.TotalPhysicalMemory / 1GB, 2)
        Manufacturer = $computerInfo.Manufacturer
        Model = $computerInfo.Model
    }
    
    return $systemInfo
}

function Test-MemoryUsage {
    param(
        [hashtable]$SystemInfo,
        [int]$ThresholdGB
    )
    
    Write-Host "Checking memory usage..." -ForegroundColor Yellow
    
    # Get memory info - good place for a conditional breakpoint
    # Use local query for better reliability
    $memory = Get-CimInstance -ClassName Win32_OperatingSystem
    $freeMemoryGB = [Math]::Round($memory.FreePhysicalMemory / 1MB, 2)
    $usedMemoryGB = $SystemInfo.TotalRAM_GB - $freeMemoryGB
    $memoryPercent = [Math]::Round(($usedMemoryGB / $SystemInfo.TotalRAM_GB) * 100, 2)
    
    $memoryStatus = @{
        TotalGB = $SystemInfo.TotalRAM_GB
        UsedGB = $usedMemoryGB
        FreeGB = $freeMemoryGB
        UsedPercent = $memoryPercent
        IsHighUsage = $usedMemoryGB -gt $ThresholdGB
    }
    
    if ($memoryStatus.IsHighUsage) {
        Write-Warning "High memory usage detected: $($memoryStatus.UsedPercent)%"
    }
    
    return $memoryStatus
}

function Test-DiskSpace {
    param([int]$ThresholdPercent)
    
    Write-Host "Checking disk space..." -ForegroundColor Yellow
    
    $diskInfo = @()
    $disks = Get-CimInstance -ClassName Win32_LogicalDisk | Where-Object { $_.DriveType -eq 3 }
    
    foreach ($disk in $disks) {
        $freeSpacePercent = [Math]::Round(($disk.FreeSpace / $disk.Size) * 100, 2)
        $usedSpacePercent = 100 - $freeSpacePercent
        
        $diskStatus = @{
            Drive = $disk.DeviceID
            SizeGB = [Math]::Round($disk.Size / 1GB, 2)
            FreeGB = [Math]::Round($disk.FreeSpace / 1GB, 2)
            UsedPercent = $usedSpacePercent
            IsLowSpace = $usedSpacePercent -gt $ThresholdPercent
        }
        
        $diskInfo += $diskStatus
        
        if ($diskStatus.IsLowSpace) {
            Write-Warning "Low disk space on $($disk.DeviceID): $($diskStatus.UsedPercent)% used"
        }
    }
    
    return $diskInfo
}

function Get-RunningServices {
    Write-Host "Checking critical services..." -ForegroundColor Yellow
    
    $criticalServices = @('Spooler', 'BITS', 'Winmgmt', 'Schedule', 'EventLog')
    $serviceStatus = @()
    
    foreach ($serviceName in $criticalServices) {
        try {
            $service = Get-Service -Name $serviceName -ErrorAction Stop
            $serviceInfo = @{
                Name = $service.Name
                Status = $service.Status
                StartType = $service.StartType
                IsRunning = $service.Status -eq 'Running'
            }
            $serviceStatus += $serviceInfo
        }
        catch {
            Write-Warning "Could not check service: $serviceName"
        }
    }
    
    return $serviceStatus
}

# Main execution
Write-Host "=== System Health Check Started ===" -ForegroundColor Cyan

try {
    # Step 1: Get system information
    $systemInfo = Get-SystemInfo -Computer $ComputerName
    Write-Host "System: $($systemInfo.ComputerName) - $($systemInfo.OS)" -ForegroundColor Green
    
    # Step 2: Check memory
    $memoryInfo = Test-MemoryUsage -SystemInfo $systemInfo -ThresholdGB $MemoryThresholdGB
    
    # Step 3: Check disk space
    $diskInfo = Test-DiskSpace -ThresholdPercent $DiskThresholdPercent
    
    # Step 4: Check services
    $serviceInfo = Get-RunningServices
    
    # Create summary report
    $report = @{
        Timestamp = Get-Date
        System = $systemInfo
        Memory = $memoryInfo
        Disks = $diskInfo
        Services = $serviceInfo
        OverallHealth = "Good" # We'll modify this based on findings
    }
    
    # Determine overall health
    $issues = @()
    if ($memoryInfo.IsHighUsage) { $issues += "High Memory Usage" }
    if ($diskInfo | Where-Object { $_.IsLowSpace }) { $issues += "Low Disk Space" }
    if ($serviceInfo | Where-Object { !$_.IsRunning }) { $issues += "Stopped Services" }
    
    if ($issues.Count -gt 0) {
        $report.OverallHealth = "Issues Found: $($issues -join ', ')"
        Write-Warning "System health check completed with issues"
    } else {
        Write-Host "System health check completed successfully!" -ForegroundColor Green
    }
    
    # Output final report
    Write-Host "`n=== SUMMARY ===" -ForegroundColor Cyan
    Write-Host "Overall Health: $($report.OverallHealth)"
    Write-Host "Memory Usage: $($memoryInfo.UsedPercent)%"
    Write-Host "Disk Usage: $(($diskInfo | Measure-Object UsedPercent -Average).Average.ToString('F2'))% average"
    Write-Host "Services: $(($serviceInfo | Where-Object IsRunning).Count)/$($serviceInfo.Count) running"
}
catch {
    Write-Error "System health check failed: $($_.Exception.Message)"
    throw
}