# 扫码虾

一个简洁的 Flutter 扫码工具：识别二维码后优先使用 Android Chrome 打开结果。Chrome 不可用时，自动回退到系统外部浏览器。

## 已实现

- CameraX + ML Kit 实时识别二维码
- Android 远距离二维码自动缩放
- 支持时可手动切换系统暴露的长焦镜头
- 点按预览画面对焦、手电筒补光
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

“长焦”按钮只在 ColorOS 通过 Android Camera2/CameraX 向第三方应用暴露长焦镜头时启用。“自动”模式会根据 ML Kit 的识别结果请求变焦；最终是切换到 3×/6× 光学镜头，还是使用数码变焦，由 OPPO 的相机 HAL 决定。
