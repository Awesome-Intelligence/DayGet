# DayGet logo 资产留档

- 换装日期：2026-12-29 再加粗版（第三版，同构图同包围盒、笔触再加粗，用户连续要求加粗；源图不重绘/不裁切/不改色/不加字；上一版粗线源图 MD5 `66515e756ff42e2698c3de5002ad30bf` 已由本版替换，更早的细线源图 MD5 `1c21097a4d8ddf59028156586d3c95b3` 已替换）。
- 图形：黑白手绘日出 + 打勾地平线，白底、无透明通道（1024×1024 RGB）。
- 源图：`dayget-logo-icon-1024.png`（本目录，原样留档，MD5 `13d52de28d997fca0c3265b50802cda9`）。
- `dayget-app-logo.png`（192×192）：设置页 `BrandFooter.appLogo` 位用，由源图等比缩放，门禁/打包需要故在 `pubspec.yaml` 声明；1024 源图留档不打包。
- 所有平台尺寸均由源图用 `sips` 等比缩放生成（白底保留，无 alpha）。

## 尺寸表

### iOS AppIcon（`ios/Runner/Assets.xcassets/AppIcon.appiconset/`）

| 文件 | 像素 |
|---|---|
| Icon-App-20x20@1x.png / @2x / @3x | 20 / 40 / 60 |
| Icon-App-29x29@1x.png / @2x / @3x | 29 / 58 / 87 |
| Icon-App-40x40@1x.png / @2x / @3x | 40 / 80 / 120 |
| Icon-App-60x60@2x.png / @3x | 120 / 180 |
| Icon-App-76x76@1x.png / @2x | 76 / 152 |
| Icon-App-83.5x83.5@2x.png | 167 |
| Icon-App-1024x1024@1x.png | 1024（源图直接拷贝） |

### iOS 启动页（`ios/Runner/Assets.xcassets/LaunchImage.imageset/`）

| 文件 | 像素 |
|---|---|
| LaunchImage.png | 200 |
| LaunchImage@2x.png | 400 |
| LaunchImage@3x.png | 600 |

### Android mipmap（`android/app/src/main/res/mipmap-<密度>/`）

| 密度 | ic_launcher.png | ic_launcher_foreground.png（108dp 画布，源图缩到约 72% + 白边） | launch_image.png（240dp） |
|---|---|---|---|
| mdpi | 48 | 108（内图 78） | 240 |
| hdpi | 72 | 162（内图 117） | 360 |
| xhdpi | 96 | 216（内图 156） | 480 |
| xxhdpi | 144 | 324（内图 233） | 720 |
| xxxhdpi | 192 | 432（内图 311） | 960 |

自适应图标：`mipmap-anydpi-v26/ic_launcher.xml`（background=`@color/ic_launcher_background`，foreground=`@mipmap/ic_launcher_foreground`），`values/ic_launcher_background.xml` 为 `#FFFFFF`。

## 重生成方法（sips）

```sh
SRC=apps/dayget/assets/logo/dayget-logo-icon-1024.png
# 等比缩放到 N×N
sips -z N N "$SRC" --out 目标.png
# Android 自适应前景：先缩到内图尺寸，再用白色补边到全画布
sips -z 78 78 "$SRC" --out /tmp/fg.png
sips --padToHeightWidth 108 108 --padColor FFFFFF /tmp/fg.png --out ic_launcher_foreground.png
# 1024 营销图/留档图直接拷贝源图
cp "$SRC" Icon-App-1024x1024@1x.png
```

### 桌面端图标（macOS / Windows，2026-12-29 新增）

| 平台 | 文件 | 像素 |
|---|---|---|
| macOS `macos/Runner/Assets.xcassets/AppIcon.appiconset/` | app_icon_16/32/64/128/256/512/1024.png | 16 / 32 / 64 / 128 / 256 / 512 / 1024（1024 直接拷贝源图） |
| Windows `windows/runner/resources/app_icon.ico` | 多帧 PNG 封装 ICO（Vista+ PNG payload） | 16 / 24 / 32 / 48 / 64 / 256 |

均由同一 1024 粗线源图用 `sips` 等比缩放生成（白底保留，无 alpha）。
