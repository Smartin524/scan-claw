# 扫码虾

一个简洁的 Flutter 扫码工具：扫到什么码就交给最合适的 App，覆盖中国大陆与海外（东南亚、日韩）常见场景。

## 已实现

- CameraX + 华为 Scan Kit 实时识别二维码、条形码、PDF417、Aztec、Data Matrix 等码制，码太小时自动放大
- 仅识别中心落在中央取景框内的码，减少框外误触，同时允许大码略超出取景框
- 在 0.5 秒收集窗口内识别到多个码时冻结画面，显示红点和可点击标签
- 从系统图库选择图片或分享图片给扫码虾识别

## 扫码结果去向

| 码 | 去向 |
|---|---|
| 网页链接 | 已安装对应 App（淘宝、小红书、WhatsApp、Grab、Google 地图等）就直接打开，否则 Chrome |
| 微信支付码、小程序链接 | 直接进入微信；其他微信码打开微信“扫一扫”；公众号文章用浏览器打开 |
| 支付宝链接、EMVCo 支付码（DuitNow、SGQR/PayNow、PromptPay 等）、新加坡 NETS、Touch 'n Go、日本 PayPay、韩国 Kakao Pay、银联 | 支付宝（Alipay+） |
| Wi-Fi | 系统“保存网络”对话框 |
| 两步验证（otpauth、Microsoft phonefactor）、通行密钥（FIDO） | 系统中的验证器或通行密钥服务；不记历史、不复制、不搜索 |
| 名片（vCard / MECARD）、日程（VEVENT） | 系统“新建联系人 / 新建日程” |
| 电话、短信、邮件、地图坐标 | 拨号盘、短信、邮件、地图 App |
| 商品条码（EAN / UPC） | 在 App 内显示，可搜淘宝、京东、谷歌 |
| 登机牌（IATA BCBP） | 在 App 内显示乘客、航班、航线、日期、座位、订座记录 |
| 中国电子发票 | 在 App 内显示发票类型、号码、金额、日期，可去税务局查验 |
| eSIM 激活码（LPA） | 在 App 内显示 SM-DP+ 地址和激活码，可复制并打开 SIM 卡设置；不记历史 |
| 其他文本 | 在 App 内显示，可复制、交给支付宝；像快递单号时可查快递 |

无法打开目标 App 时提示原因；非敏感内容会自动复制。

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
