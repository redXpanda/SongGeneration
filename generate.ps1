$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($args.Count -lt 3) {
    Write-Host "Usage: .\generate.ps1 <ckpt_path> <input_jsonl> <save_dir> [--not_use_flash_attn] [--low_mem] [--separate|--bgm|--vocal]"
    exit 1
}

$env:PYTHONDONTWRITEBYTECODE = "1"
$env:TRANSFORMERS_CACHE = Join-Path $scriptRoot "third_party/hub"
$env:NCCL_HOME = "/usr/local/tccl"

$pythonPathEntries = @(
    (Join-Path $scriptRoot "codeclm/tokenizer/"),
    $scriptRoot,
    (Join-Path $scriptRoot "codeclm/tokenizer/Flow1dVAE/"),
    (Join-Path $scriptRoot "codeclm/tokenizer/")
)

if ($env:PYTHONPATH) {
    $pythonPathEntries += $env:PYTHONPATH
}

$env:PYTHONPATH = ($pythonPathEntries -join ";")
$env:OMP_NUM_THREADS = "1"
$env:MKL_NUM_THREADS = "1"
$env:CUDA_LAUNCH_BLOCKING = "0"

$ckptPath = $args[0]
$jsonl = $args[1]
$saveDir = $args[2]
$allArgs = @($args)

$useFlashAttn = $true
$lowMem = $false
$generateType = "mixed"

if ($allArgs -contains "--not_use_flash_attn") {
    $useFlashAttn = $false
}

if ($allArgs -contains "--low_mem") {
    $lowMem = $true
}

if ($allArgs -contains "--separate") {
    $generateType = "separate"
}

if ($allArgs -contains "--bgm") {
    $generateType = "bgm"
}

if ($allArgs -contains "--vocal") {
    $generateType = "vocal"
}

$pythonArgs = @(
    (Join-Path $scriptRoot "generate.py"),
    "--ckpt_path", $ckptPath,
    "--input_jsonl", $jsonl,
    "--save_dir", $saveDir,
    "--generate_type", $generateType
)

if ($useFlashAttn) {
    if ($lowMem) {
        Write-Host "Use Flash Attention + Low Memory Mode"
        $pythonArgs += "--use_flash_attn"
        $pythonArgs += "--low_mem"
    }
    else {
        Write-Host "Use Flash Attention + Auto Memory Mode"
        $pythonArgs += "--use_flash_attn"
    }
}
elseif ($lowMem) {
    Write-Host "Not Use Flash Attention + Low Memory Mode"
    $pythonArgs += "--low_mem"
}
else {
    Write-Host "Not Use Flash Attention + Auto Memory Mode"
}

& python @pythonArgs
exit $LASTEXITCODE
