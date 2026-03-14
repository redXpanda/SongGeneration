# 设置环境变量
$env:OMP_NUM_THREADS="1"
$env:MKL_NUM_THREADS="1"
$env:CUDA_LAUNCH_BLOCKING="0"
$env:USER="root"
$env:PYTHONDONTWRITEBYTECODE="1"
$env:TRANSFORMERS_CACHE="$(Get-Location)/third_party/hub"
$env:NCCL_HOME="/usr/local/tccl"

# 设置 PYTHONPATH
$CurrentPath = Get-Location
$env:PYTHONPATH = "$CurrentPath/codeclm/tokenizer/;$CurrentPath;$CurrentPath/codeclm/tokenizer/Flow1dVAE/;$CurrentPath/codeclm/tokenizer/;$env:PYTHONPATH"

# 获取命令行参数并执行
$CKPT_PATH = $args[0]
$EXTRA_ARGS = @()
if ($args.Length -gt 1) {
    $EXTRA_ARGS = $args[1..($args.Length - 1)]
}

# 执行 Python 脚本
.venv\Scripts\python.exe tools/gradio/app.py $CKPT_PATH @EXTRA_ARGS

# 例如 .\rungradio.ps1 "songgeneration_v2_large" "--not_use_flash_attn" "--low_mem"
