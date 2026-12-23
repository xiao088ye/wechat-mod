# WCLocate - 微信虚拟定位插件

iOS 越狱插件，为微信提供虚拟定位功能。支持地图选点、地点搜索、拖拽定位、海拔伪装及坐标纠偏。

## 功能

- **一键开关** — 在微信「我」页面直接控制虚拟定位的启用/关闭
- **地图选点** — 内置地图界面，拖拽/搜索选择任意目标位置
- **地点搜索** — 支持关键词搜索地点，快速定位
- **海拔伪装** — 可自定义海拔高度，设为 0 则使用手机真实海拔
- **坐标纠偏** — 自动完成 GCJ-02（火星坐标）与 WGS-84 之间的转换
- **多处拦截** — 同时 Hook `CLLocationManager` 和腾讯 `TencentLBS`，覆盖微信所有定位场景

## 截图

> 在微信「我」页面顶部会出现「WCLocate 虚拟定位」入口，点击进入设置页面，可选择目标位置、配置海拔、开关定位伪装。已适配插件管理。

## 安装

### 系统要求

- iOS 15.0+
- 越狱环境（rootless 方案，如 Dopamine、palera1n 等）
- 支持巨魔注入
- 支持证书自签

### 方式一：下载预编译包

从 [Releases](https://github.com/11195666/wclocate/releases) 页面下载 `.deb` 文件，使用包管理器（Sileo / Zebra）安装，或通过命令行：

```bash
dpkg -i wclocate_*.deb
```

### 方式二：从源码编译

需要安装 [Theos](https://theos.dev/) 开发环境。

```bash
git clone https://github.com/11195666/wclocate.git
cd wclocate
make package FINALPACKAGE=1
```

编译完成后在 `packages/` 目录下获得 `.deb` 安装包。

## 使用说明

1. 打开微信，进入「我」页面
2. 点击「WCLocate 虚拟定位」
3. 打开「启用虚拟定位」开关
4. 点击「选择目标定位」进入地图选取目标位置
5. 可选：点击「海拔高度」设置自定义海拔
6. 返回微信，定位即生效。如未生效请重启微信

## 技术原理

WCLocate 基于 [MobileSubstrate](https://github.com/DHowett/theos) (Cydia Substrate) 实现，通过以下方式拦截定位：

- **CLLocationManager Hook** — 通过透明代理（`WCLocateProxy`）拦截 `CLLocationManagerDelegate` 回调，将真实坐标替换为假坐标
- **TencentLBS Hook** — 直接 Hook 腾讯定位 SDK 的 `TencentLBSLocationManager` 和 `TencentLBSLocation`，拦截其定位回调与坐标属性
- **UI 注入** — Hook `UIViewController` 的 `viewWillAppear:`，在微信「我」页面的 TableView 中注入设置入口

坐标存储使用 `CFPreferences`（domain: `WCLocate`），与微信进程共享。

## 项目结构

```
├── Makefile                  # Theos 编译配置
├── control                   # 包信息
├── WCLocate.plist            # MobileSubstrate 过滤配置（仅注入微信）
├── Tweak.xm                  # 核心 Hook 逻辑（Logos 语法）
├── WCLocateSettingsVC.h/m    # 设置页面
├── WCLocateMapVC.h/m         # 地图选点页面
└── README.md
```

## 免责声明

本项目仅供学习和研究使用，请勿用于任何违反法律法规或微信用户协议的用途。使用本插件所产生的任何后果由使用者自行承担。

## 许可证

本项目采用 [MIT License](LICENSE) 开源。
