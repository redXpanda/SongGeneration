$script:repoRoot = (Get-Location).Path
$script:scriptPath = Join-Path $script:repoRoot "generate.ps1"
$script:tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("songgeneration-generate-tests-" + [System.Guid]::NewGuid().ToString("N"))
$script:stubDir = Join-Path $script:tempRoot "bin"
$script:logFile = Join-Path $script:tempRoot "python-call.log"
$script:originalPath = $env:PATH

Describe "generate.ps1" {
    function Invoke-GenerateScript {
        param(
            [string[]]$Arguments
        )

        Remove-Item $script:logFile -ErrorAction SilentlyContinue
        $env:STUB_LOG = $script:logFile
        $env:PATH = "$script:stubDir;$script:originalPath"

        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script:scriptPath @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw "generate.ps1 exited with code $LASTEXITCODE"
        }

        Get-Content $script:logFile
    }

    BeforeAll {
        New-Item -ItemType Directory -Path $script:stubDir -Force | Out-Null

        @'
@echo off
setlocal EnableDelayedExpansion
> "%STUB_LOG%" (
  echo ARGS:%*
  echo PYTHONDONTWRITEBYTECODE=!PYTHONDONTWRITEBYTECODE!
  echo TRANSFORMERS_CACHE=!TRANSFORMERS_CACHE!
  echo NCCL_HOME=!NCCL_HOME!
  echo PYTHONPATH=!PYTHONPATH!
  echo OMP_NUM_THREADS=!OMP_NUM_THREADS!
  echo MKL_NUM_THREADS=!MKL_NUM_THREADS!
  echo CUDA_LAUNCH_BLOCKING=!CUDA_LAUNCH_BLOCKING!
)
exit /b 0
'@ | Set-Content -Path (Join-Path $script:stubDir "python.cmd") -Encoding ASCII
    }

    AfterAll {
        $env:PATH = $script:originalPath
        Remove-Item Env:STUB_LOG -ErrorAction SilentlyContinue
        Remove-Item $script:tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "passes default mixed generation arguments with flash attention enabled" {
        $lines = Invoke-GenerateScript -Arguments @("ckpt", "input.jsonl", "out")

        ($lines -contains "ARGS:$script:repoRoot\generate.py --ckpt_path ckpt --input_jsonl input.jsonl --save_dir out --generate_type mixed --use_flash_attn") | Should Be $true
        ($lines -contains "PYTHONDONTWRITEBYTECODE=1") | Should Be $true
        ($lines -contains "TRANSFORMERS_CACHE=$script:repoRoot\third_party\hub") | Should Be $true
        ($lines -contains "OMP_NUM_THREADS=1") | Should Be $true
        ($lines -contains "MKL_NUM_THREADS=1") | Should Be $true
        ($lines -contains "CUDA_LAUNCH_BLOCKING=0") | Should Be $true
    }

    It "passes low memory and separate mode flags when requested" {
        $lines = Invoke-GenerateScript -Arguments @("ckpt", "input.jsonl", "out", "--low_mem", "--separate")

        ($lines -contains "ARGS:$script:repoRoot\generate.py --ckpt_path ckpt --input_jsonl input.jsonl --save_dir out --generate_type separate --use_flash_attn --low_mem") | Should Be $true
    }

    It "disables flash attention and selects vocal mode when requested" {
        $lines = Invoke-GenerateScript -Arguments @("ckpt", "input.jsonl", "out", "--not_use_flash_attn", "--vocal")

        ($lines -contains "ARGS:$script:repoRoot\generate.py --ckpt_path ckpt --input_jsonl input.jsonl --save_dir out --generate_type vocal") | Should Be $true
    }
}
