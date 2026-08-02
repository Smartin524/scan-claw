# 扫码虾

一个简洁的 Flutter 扫码工具：普通网页使用 Chrome 打开，微信和支付宝收款码自动进入对应 App，通用支付码默认交给支付宝处理。

## 已实现

- CameraX + ML Kit 实时识别二维码
- 仅识别完整位于中央取景框内的二维码，减少框外误触
- 在 0.5 秒收集窗口内识别到多个二维码时冻结画面，显示红点和可点击标签
- 微信支付码和小程序链接直接进入微信，其他微信内容统一打开微信“扫一扫”
- 支付宝收款码自动进入支付宝，通用支付码默认进入支付宝
- 无品牌启动图，冷启动直接以黑色背景过渡到相机
- 切换到后台时安全释放相机，返回时保留进程并快速恢复扫码
- 按 35mm 等效焦距独立选择系统暴露的 ×1 / ×3 / ×6 镜头
- 点按预览画面对焦、手电筒补光
- 从系统图库选择图片并识别其中的二维码
- URL 安全处理：只直接打开 HTTP/HTTPS，其他内容转为 Google 搜索
- 扫码结果无法打开时自动复制

## 运行

```bash
flutter pub get
flutter run
```

查看连接的 Android 设备：

```bash
flutter devices
```

构建可安装 APK：

```bash
flutter build apk --debug
```

APK 输出位于 `build/app/outputs/flutter-apk/app-debug.apk`。

## Find X8 Ultra 镜头说明

真机已验证：

- `×1`：Camera ID 0，主摄/逻辑多摄。
- `×3`：Camera ID 4，约 73mm 等效焦距。
- `×6`：Camera ID 5，约 136mm 等效焦距。

项目内置了一份小型 `mobile_scanner` 本地扩展，通过 Camera2 的物理焦距和传感器尺寸计算 35mm 等效焦距：55–100mm 归入 ×3，100mm 以上归入 ×6。在其他 Android 设备上，只有系统暴露对应镜头时按钮才可用。
