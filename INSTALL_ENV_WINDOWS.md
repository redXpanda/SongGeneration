# SongGeneration Windows venv 安装速查

这份文档基于当前仓库在 Windows + PowerShell + `venv` 环境下的实际安装过程整理，目标是让后续环境准备尽量一次成功。

适用范围：

- Windows
- PowerShell
- Python 3.10
- NVIDIA GPU
- 使用仓库根目录下的 `.venv`

## 1. 创建并激活 venv

如果仓库里还没有 `.venv`：

```powershell
python -m venv ".venv"
```

激活环境：

```powershell
. ".venv/Scripts/Activate.ps1"
python --version
python -m pip --version
```

推荐 Python 版本：

- `3.10.x`

## 2. 弱网安装建议

普通依赖优先走清华镜像，并给 `pip` 增加超时和重试：

```powershell
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" -r "requirements.txt"
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" -r "requirements_nodeps.txt" --no-deps
```

如果镜像失败，再去掉 `-i` 直接回退官方源重试。

## 3. 按仓库说明安装基础依赖

README 的核心安装顺序是：

```powershell
python -m pip install -r "requirements.txt"
python -m pip install -r "requirements_nodeps.txt" --no-deps
```

实际在 Windows 上建议直接使用上一节带超时和重试的版本。

## 4. Windows 额外补装的依赖

`portalocker` 在当前环境下需要补一个 Windows 依赖：

```powershell
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" "pywin32"
```

如果不装，`pip check` 会报：

```text
portalocker 3.2.0 requires pywin32, which is not installed.
```

## 5. 重点坑：默认装出来可能是 CPU 版 PyTorch

只按 `requirements.txt` 安装时，`torch==2.6.0` 在 Windows 下很容易被装成 CPU 版，表现为：

```powershell
python -c "import torch; print(torch.__version__); print(torch.cuda.is_available())"
```

如果看到类似：

```text
2.6.0+cpu
False
```

说明还不能正常走 GPU 推理，需要手动切到 CUDA 轮子。

## 6. 强制切到 CUDA 版 PyTorch

这台机器最终验证通过的是 `cu126`：

```powershell
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 180 --force-reinstall --index-url "https://download.pytorch.org/whl/cu126" --extra-index-url "https://pypi.tuna.tsinghua.edu.cn/simple" --trusted-host "download.pytorch.org" "torch==2.6.0" "torchvision==0.21.0" "torchaudio==2.6.0"
```

如果 `cu126` 下载失败，可以退回 `cu124`：

```powershell
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 180 --force-reinstall --index-url "https://download.pytorch.org/whl/cu124" --extra-index-url "https://pypi.tuna.tsinghua.edu.cn/simple" --trusted-host "download.pytorch.org" "torch==2.6.0" "torchvision==0.21.0" "torchaudio==2.6.0"
```

## 7. 重点坑：CUDA 版 PyTorch 可能把 numpy 拉到 2.x

切换 CUDA 轮子后，`numpy` 可能被升到 `2.x`，导致 `dctorch` 冲突：

```text
dctorch 0.1.2 requires numpy<2.0.0,>=1.22.3, but you have numpy 2.2.6 which is incompatible.
```

直接压回 `1.26.4`：

```powershell
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" "numpy==1.26.4"
```

## 8. 可选项：flash-attn

README 里的 `flash-attn` 是可选项。

当前仓库 README 给的 wheel 示例是 Linux 轮子：

```text
flash_attn-...-linux_x86_64.whl
```

因此：

- Windows 环境不要直接照抄这个 wheel
- 没装 `flash-attn` 也可以继续使用
- 运行推理时不要强依赖它

当前仓库主入口 `generate.py --help` 可以在未安装 `flash-attn` 的情况下正常启动。

## 9. 验证命令

安装完成后，至少跑下面三组验证。

检查 PyTorch 和 CUDA：

```powershell
python -c "import torch, torchaudio, torchvision, numpy; print('torch', torch.__version__); print('cuda_available', torch.cuda.is_available()); print('torch_cuda', torch.version.cuda); print('torchaudio', torchaudio.__version__); print('torchvision', torchvision.__version__); print('numpy', numpy.__version__)"
```

检查核心导入：

```powershell
python -c "import torch, torchaudio, torchvision, diffusers, transformers, lightning, librosa, peft, dac, hydra, portalocker; print('imports-ok')"
```

检查主入口是否可启动：

```powershell
python "generate.py" --help
```

本次安装最终通过的关键信息：

- `torch 2.6.0+cu126`
- `torchaudio 2.6.0+cu126`
- `torchvision 0.21.0+cu126`
- `numpy 1.26.4`
- `torch.cuda.is_available() == True`

## 10. 已知但当前不阻塞主推理的告警

执行 `python -m pip check` 时，当前仍会看到：

```text
hydra-core 1.0.7 has requirement omegaconf<2.1,>=2.0.5, but you have omegaconf 2.2.0.
```

说明：

- 这个冲突来自仓库自己的固定依赖组合
- 当前主推理入口 `generate.py --help` 仍可正常运行
- 当前仓库里直接 `import hydra` 的位置主要在 `codeclm/tokenizer/Flow1dVAE/tools/`
- 如果后续要跑这部分工具，再单独处理 `hydra` 和 `omegaconf` 的兼容性

## 11. 额外注意事项

- `descript-audio-codec` 是安装包名，但 Python 导入名是 `dac`
- 若只验证包是否存在，不要写成 `import descript_audio_codec`
- 先确认 `nvidia-smi` 可用，再折腾 CUDA 版 PyTorch
- 当前机器 `nvidia-smi` 正常，但 `nvcc` 不在 PATH，这不影响直接使用官方 PyTorch CUDA 轮子

## 12. 推荐的最终安装顺序

如果后续需要快速复现，按这个顺序执行：

```powershell
python -m venv ".venv"
. ".venv/Scripts/Activate.ps1"
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" -r "requirements.txt"
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" -r "requirements_nodeps.txt" --no-deps
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" "pywin32"
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 180 --force-reinstall --index-url "https://download.pytorch.org/whl/cu126" --extra-index-url "https://pypi.tuna.tsinghua.edu.cn/simple" --trusted-host "download.pytorch.org" "torch==2.6.0" "torchvision==0.21.0" "torchaudio==2.6.0"
python -m pip install --disable-pip-version-check --prefer-binary --retries 10 --timeout 120 -i "https://pypi.tuna.tsinghua.edu.cn/simple" "numpy==1.26.4"
python -c "import torch; print(torch.__version__); print(torch.cuda.is_available()); print(torch.version.cuda)"
python "generate.py" --help
```
