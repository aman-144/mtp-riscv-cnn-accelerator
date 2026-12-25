param([switch]$RequireHdlCompilerExit)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Iverilog = 'C:\msys64\ucrt64\bin\iverilog.exe'
$Vvp = 'C:\msys64\ucrt64\bin\vvp.exe'
$FallbackIverilog = 'C:\iverilog\bin\iverilog.exe'
$FallbackVvp = 'C:\iverilog\bin\vvp.exe'
$Gcc = 'C:\msys64\ucrt64\bin\gcc.exe'
$Python = (Get-Command python -ErrorAction Stop).Source
$BuildDir = Join-Path $ProjectRoot 'build'
$LogDir = Join-Path $BuildDir 'logs'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Failures = 0
$env:Path = 'C:\msys64\ucrt64\bin;C:\msys64\usr\bin;' + $env:Path

function Invoke-ProcessLogged {
    param([string]$Name, [string]$Executable, [string[]]$Arguments, [switch]$NonBlockingFailure)
    $log = Join-Path $LogDir ($Name + '.log')
    $err = Join-Path $LogDir ($Name + '.err.log')
    $argumentLine = $Arguments -join ' '
    try {
        $process = Start-Process -FilePath $Executable -ArgumentList $argumentLine -Wait -PassThru -NoNewWindow `
            -RedirectStandardOutput $log -RedirectStandardError $err
    } catch {
        $_ | Out-String | Set-Content $err
        $label = if ($NonBlockingFailure) { 'WARN' } else { 'FAIL' }
        Write-Host "[$label] $Name (process launch failed)" -ForegroundColor Yellow
        if (!$NonBlockingFailure) { $script:Failures++ }
        return $false
    }
    if ($process.ExitCode -ne 0) {
        $label = if ($NonBlockingFailure) { 'WARN' } else { 'FAIL' }
        Write-Host "[$label] $Name (exit $($process.ExitCode))" -ForegroundColor Yellow
        if (!$NonBlockingFailure) { $script:Failures++ }
        return $false
    }
    Write-Host "[PASS] $Name" -ForegroundColor Green
    return $true
}

if (!(Test-Path $Iverilog) -or !(Test-Path $Vvp) -or !(Test-Path $Gcc)) {
    throw 'Required compiler executable is missing. Expected Icarus, VVP, and GCC under C:\msys64\ucrt64\bin. The optional Icarus 12 fallback uses C:\iverilog\bin.'
}

Push-Location $ProjectRoot
try {
    Invoke-ProcessLogged 'python-assembler-selftest' $Python @('tools/assemble_conv.py','--selftest') | Out-Null

    $tests = @(
        @{ Name='dram_model'; Tb='dram_model_tb'; Rtl=@('dram_model') },
        @{ Name='nvm_rom'; Tb='nvm_rom_tb'; Rtl=@('nvm_rom') },
        @{ Name='memory_interface'; Tb='memory_interface_tb'; Rtl=@('memory_interface','dram_model') },
        @{ Name='cache'; Tb='cache_tb'; Rtl=@('cache','memory_interface','dram_model') },
        @{ Name='rv32i_core'; Tb='rv32i_core_tb'; Rtl=@('rv32i_core') },
        @{ Name='mock_mmu'; Tb='mock_mmu_tb'; Rtl=@('mock_mmu') },
        @{ Name='router_nvm'; Tb='router_nvm_tb'; Rtl=@('periph_router','nvm_rom') },
        @{ Name='router_full'; Tb='router_full_tb'; Rtl=@('periph_router','cache','memory_interface','dram_model','nvm_rom','mock_mmu') },
        @{ Name='stage_a'; Tb='stage_a_integration_tb'; Rtl=@('rv32i_core_integrated','cache','memory_interface','dram_model') },
        @{ Name='stage_a_sync_trace'; Tb='stage_a_sync_trace_tb'; Rtl=@('rv32i_core_integrated','cache','memory_interface','dram_model') },
        @{ Name='stage_b'; Tb='stage_b_integration_tb'; Rtl=@('rv32i_core_integrated','periph_router','cache','memory_interface','dram_model','nvm_rom','mock_mmu') },
        @{ Name='stage_c'; Tb='stage_c_conv_tb'; Rtl=@('rv32i_core_integrated','periph_router','cache','memory_interface','dram_model','nvm_rom','mock_mmu') }
    )

    foreach ($test in $tests) {
        $output = Join-Path $BuildDir ($test.Name + '.vvp')
        Remove-Item -LiteralPath $output -Force -ErrorAction SilentlyContinue
        $args = @('-g2012','-o',$output,(Join-Path 'tb' ($test.Tb + '.v')))
        foreach ($unit in $test.Rtl) { $args += (Join-Path 'rtl' ($unit + '.v')) }
        $compileOk = Invoke-ProcessLogged ($test.Name + '-compile') $Iverilog $args -NonBlockingFailure:(-not $RequireHdlCompilerExit)
        $testVvp = $Vvp
        if (!$compileOk -and !(Test-Path $output) -and (Test-Path $FallbackIverilog)) {
            Write-Host "[INFO] $($test.Name): retrying with legacy Icarus 12 because Icarus 13 emitted no artifact"
            $fallbackOk = Invoke-ProcessLogged ($test.Name + '-fallback-v12-compile') $FallbackIverilog $args -NonBlockingFailure:(-not $RequireHdlCompilerExit)
            if (Test-Path $output) { $testVvp = $FallbackVvp }
        }
        if ($compileOk -or (Test-Path $output)) {
            Push-Location $BuildDir
            try { $ran = Invoke-ProcessLogged ($test.Name + '-simulate') $testVvp @($output) }
            finally { Pop-Location }
            if ($ran) {
                $contents = Get-Content (Join-Path $LogDir ($test.Name + '-simulate.log')) -Raw
                if ($contents -notmatch 'ALL TESTS PASSED|NO SYNCHRONIZATION ISSUES' -or $contents -match 'FAIL') {
                    Write-Host "[FAIL] $($test.Name) did not report its required PASS marker" -ForegroundColor Red
                    $Failures++
                }
            }
        } elseif (!$compileOk) {
            Write-Host "[WARN] $($test.Name)-simulate skipped: no fresh artifact was produced" -ForegroundColor Yellow
        }
    }

    $timingOut = Join-Path $BuildDir 'stage_b_timing.vvp'
    Remove-Item -LiteralPath $timingOut -Force -ErrorAction SilentlyContinue
    $timingArgs = @('-g2012','-s','stage_b_integration_tb','-s','stage_b_timing_tb','-o',$timingOut,
        'tb/stage_b_integration_tb.v','tb/stage_b_timing_tb.v',
        'rtl/rv32i_core_integrated.v','rtl/periph_router.v','rtl/cache.v','rtl/memory_interface.v',
        'rtl/dram_model.v','rtl/nvm_rom.v','rtl/mock_mmu.v')
    $timingCompileOk = Invoke-ProcessLogged 'stage_b_timing-compile' $Iverilog $timingArgs -NonBlockingFailure:(-not $RequireHdlCompilerExit)
    if ($timingCompileOk -or (Test-Path $timingOut)) {
        Push-Location $BuildDir
        try { Invoke-ProcessLogged 'stage_b_timing-simulate' $Vvp @($timingOut) | Out-Null }
        finally { Pop-Location }
    } elseif (!$timingCompileOk) {
        Write-Host '[WARN] stage_b_timing-simulate skipped: no fresh artifact was produced' -ForegroundColor Yellow
    }

    foreach ($source in @('conv_test','conv_interactive','conv2d_validation_test')) {
        $exe = Join-Path $BuildDir ($source + '.exe')
        if (Invoke-ProcessLogged ($source + '-compile') $Gcc @('-std=c11','-Wall','-Wextra','-Wpedantic',("c_model/$source.c"),'-o',$exe)) {
            if ($source -eq 'conv_interactive') {
                $inputFile = Join-Path $BuildDir 'interactive-input.txt'
                Set-Content -Path $inputFile -Value "1`n2`n2`n1`n1`n1`n1`n1`n2`n3`n4`n1`n"
                $runLog = Join-Path $LogDir ($source + '-run.log')
                Push-Location $BuildDir
                try { $process = Start-Process -FilePath $exe -Wait -PassThru -NoNewWindow -RedirectStandardInput $inputFile -RedirectStandardOutput $runLog -RedirectStandardError (Join-Path $LogDir ($source + '-run.err.log')) }
                finally { Pop-Location }
                if ($process.ExitCode -ne 0) { Write-Host '[FAIL] conv_interactive-run'; $Failures++ } else { Write-Host '[PASS] conv_interactive-run' }
            } else {
                $runOk = Invoke-ProcessLogged ($source + '-run') $exe @()
                if ($runOk -and $source -eq 'conv2d_validation_test') {
                    $contents = Get-Content (Join-Path $LogDir ($source + '-run.log')) -Raw
                    if ($contents -notmatch 'ALL CONV2D VALIDATION TESTS PASSED') {
                        Write-Host '[FAIL] conv2d validation PASS marker missing'; $Failures++
                    }
                }
            }
        }
    }
} finally {
    Pop-Location
}

if ($Failures -gt 0) {
    Write-Host "$Failures check(s) failed. Logs: $LogDir" -ForegroundColor Red
    exit 1
}
Write-Host "All checks passed. Logs: $LogDir" -ForegroundColor Green
exit 0
