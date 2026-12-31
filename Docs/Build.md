# 构建与测试

目标架构为 arm64，应用部署目标为 macOS 14。普通用户请优先下载 [DMG 安装包](https://github.com/DRikka1/MianDeng/releases/download/v1.0.0-beta.2/MianDeng-1.0.0-beta.2-arm64.dmg)。仓库不包含开发者证书、配对链接或个人偏好文件。

## 公开测试版

安装支持 Swift 5 语言模式的近期 Xcode 命令行工具或完整 Xcode，在源码根目录执行以下命令。

```sh
bash Tools/test.sh
bash Tools/integration.sh
bash build.sh
```

输出为 `dist/眠灯.app`。构建默认使用临时签名和本机快捷指令链接。复制到应用程序目录后再运行。第一次安装和签名变化后的组件更新需要管理员授权。测试使用模拟线缆和本地匿名 XPC，不会安装系统服务。

如需复核界面，在有图形会话的 Mac 上运行 `bash Tools/preview.sh`。它使用独立的模拟数据，检查时间区展开、连续切换、关闭和重新打开，并把十二张浅色及深色预览存到 `.build/previews`。发布版排除了预览入口。图标和安装背景由 `Tools/Art.swift` 与 `App/Emblem.swift` 在构建时生成。

## 带团队标识的本地构建

如已有自己的 Apple Development 证书和完整 Xcode，可构建使用 [SetFocusFilterIntent](https://developer.apple.com/documentation/appintents/defining-your-app-s-focus-filter) 的版本。

```sh
MD_SIGN_IDENTITY="Apple Development" bash build.sh
```

请确保 Xcode 能找到 `appintentsmetadataprocessor`。有多张证书时使用需要的签名身份。此版本使用「系统设置 → 专注模式 → 睡眠 → 添加过滤条件 → 眠灯」，打开「熄灭指示灯」后添加。原生过滤条件只跟随其配置到的专注模式。使用此版本时请停用旧版关联的快捷指令。

Apple Development 适合本机开发测试。正式对外分发需要使用适合分发的 Developer ID Application 证书并完成 [Apple 公证流程](https://developer.apple.com/macos/distribution/)。公开测试版的打包脚本强制使用临时签名，不会把开发者个人证书打进镜像。

## 生成公开测试版 DMG

生成拖拽安装界面需要 Python 3 与下列打包工具。它们不会成为 App 的运行依赖。

```sh
python3 -m venv .build/dmg-venv
.build/dmg-venv/bin/python -m pip install -r Tools/requirements-dmg.txt
MD_PYTHON="$PWD/.build/dmg-venv/bin/python" bash Tools/package.sh
```

脚本会重新编译应用、检查签名类型，创建压缩安装映像，再以只读方式挂载校验内部签名、应用程序目录链接和两个可执行文件。DMG 和 `SHA256SUMS.txt` 写到 `dist` 目录。每次重新制作磁盘映像的时间戳和文件系统标识可能不同，发布时应一起上传本次生成的校验文件。

公开发布仅使用源码、DMG 与校验文件。不要公开上传开发签名副本、密钥、个人测试日志、配对链接或用户偏好设置。
