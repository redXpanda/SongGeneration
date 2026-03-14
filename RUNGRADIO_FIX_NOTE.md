# `rungradio.ps1` 修复笔记

这份笔记记录本次在 Windows + PowerShell + `.venv` 环境下修复 `rungradio.ps1` 启动失败的过程，方便后续复现和排查。

## 1. 现象

直接执行：

```powershell
.\rungradio.ps1 songgeneration_v2_large
```

最初报错为：

```text
ImportError: huggingface-hub>=0.19.3,<1.0 is required ... but found huggingface-hub==1.7.1
```

后续在修复依赖冲突后，又暴露出两个 Gradio 相关问题：

1. `gradio_client` 在生成 API schema 时抛出：

   ```text
   TypeError: argument of type 'bool' is not iterable
   ```

2. 某些启动场景下还会看到：

   ```text
   ValueError: When localhost is not accessible, a shareable link must be created.
   ```

## 2. 根因分析

### 2.1 依赖版本冲突

仓库当前核心依赖约束是：

- `transformers==4.37.2`
- `huggingface-hub==0.25.2`

但手动安装的 `gradio 6.x` 会把 `huggingface-hub` 拉到更高版本区间，导致：

- `gradio 6.x` 需要 `huggingface-hub >= 0.33.5`
- `transformers 4.37.2` 要求 `huggingface-hub < 1.0`

本地环境实际被装成了：

- `gradio==6.9.0`
- `gradio_client==2.3.0`
- `huggingface-hub==1.7.1`

这会让 `transformers` 在导入阶段直接失败。

### 2.2 Gradio 4.x 下的 `Audio(type="filepath")` schema 问题

回退到兼容版本后，`tools/gradio/app.py` 仍会在 Gradio 构建 API 信息时失败。

最小复现表明：

- `gr.Audio(type="filepath")` 对应的 `FileData` schema 中包含 `additionalProperties: true`
- 当前 `gradio_client` 在某条 schema 解析路径里会把布尔值当成可迭代对象处理
- 只要该事件被暴露为 API 端点，`demo.get_api_info()` 就会报错

但如果把按钮事件设置为 `api_name=False`，这个问题可以稳定绕开。

### 2.3 `localhost` 可达性检查

原始代码使用：

```python
demo.launch(server_name="0.0.0.0", server_port=8081)
```

在当前 Windows 环境下，这可能触发 Gradio 对 `localhost` 可达性的额外检查，导致启动时抛 `share=True` 相关错误。

改为默认监听 `127.0.0.1` 后更稳。

## 3. 本次修复内容

### 3.1 调整依赖版本

最终使用的兼容版本组合：

- `gradio==4.44.1`
- `gradio-client==1.3.0`
- `huggingface-hub==0.25.2`
- `transformers==4.37.2`
- `numpy==1.26.4`

修复命令：

```powershell
& ".venv/Scripts/python.exe" -m pip install --force-reinstall "gradio==4.44.1" "gradio-client==1.3.0" "huggingface-hub==0.25.2"
& ".venv/Scripts/python.exe" -m pip install "numpy==1.26.4"
```

另外，已将以下版本写回 `requirements.txt`：

```text
gradio==4.44.1
gradio-client==1.3.0
```

### 3.2 修改 `tools/gradio/app.py`

做了三类最小修改：

1. 关闭两个按钮事件的 API 暴露：

   - `generate_btn.click(..., api_name=False)`
   - `generate_bgm_btn.click(..., api_name=False)`

2. 禁用 Gradio analytics：

   ```python
   os.environ.setdefault("GRADIO_ANALYTICS_ENABLED", "False")
   ```

3. 调整默认监听地址并支持环境变量覆盖：

   ```python
   server_name = os.getenv("GRADIO_SERVER_NAME", "127.0.0.1")
   server_port = int(os.getenv("GRADIO_SERVER_PORT", "8081"))
   demo.launch(server_name=server_name, server_port=server_port)
   ```

### 3.3 增加回归测试

新增测试文件：

- `tests/test_gradio_app.py`

测试目标：

- 使用 fake `LeVoInference` 注入方式加载 `tools/gradio/app.py`
- 验证 `demo.get_api_info()` 不再抛异常

## 4. 验证结果

### 4.1 测试

执行：

```powershell
& ".venv/Scripts/python.exe" -m unittest discover -s tests -p "test_gradio_app.py"
```

结果：

```text
Ran 1 test in ...
OK
```

### 4.2 启动验证

执行：

```powershell
$env:GRADIO_SERVER_PORT="8082"
.\rungradio.ps1 songgeneration_v2_large
```

验证时确认：

- 端口 `8082` 成功进入 `Listen`
- 进程不再因为 `huggingface-hub` 版本冲突退出
- 进程不再因为 `gradio_client` schema 错误退出

## 5. 当前已知但不阻塞的问题

### 5.1 `pip check` 仍有一条旧冲突

当前还有：

```text
hydra-core 1.0.7 has requirement omegaconf<2.1,>=2.0.5, but you have omegaconf 2.2.0
```

这条是仓库现有依赖组合留下的问题，本次未处理，因为它不阻塞 `rungradio.ps1` 和当前 Gradio UI 启动。

### 5.2 运行时 warning

当前启动时仍可能看到：

```text
FutureWarning: Using `TRANSFORMERS_CACHE` is deprecated ...
Using `is_flash_attn_available` is deprecated ...
```

这两条目前属于 warning，不影响启动成功。

## 6. 后续建议

1. 重建环境时，直接按 `requirements.txt` 安装，避免再次手动装到 `gradio 6.x`
2. 如果 `8081` 被占用，先换端口再启动：

   ```powershell
   $env:GRADIO_SERVER_PORT="8082"
   .\rungradio.ps1 songgeneration_v2_large
   ```

3. 如果后续需要暴露正式 API，再单独评估是否升级整套 Gradio / FastAPI / gradio-client 组合，而不是只升单个包
