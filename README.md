# WXModMenu —— 微信主题 / 伪定位 / 防撤回（iOS 未签名 IPA）

给 iOS 微信 8.0.64 准备的轻量增强注入包，包含：

- **主题**：加载酸果主题插件 `sutuplus.dylib`（来自 `assets/sutuplus.deb`），启动微信时按开关 dlopen。
- **虚拟定位**：hook `CLLocationManager` 与腾讯定位（`TencentLBSLocationManager` / `TencentLBSLocation`），在自带的 `WXMapVC` 地图上选点（GCJ-02 ↔ WGS-84 转换）保存为 WGS-84，支持海拔。
- **防撤回**：hook `CMessageMgr -onRevokeMsg:`，撤回消息转为本地提示“你/对方撤回了一条消息：原文”（可开关）。
- **聚合入口**：微信“设置/更多”页里新增 **微信助手** 行，内含以上全部开关与地图选点。
- 纯 Objective-C runtime hook（`method_setImplementation`），不依赖 Mobilesubstrate/Logos；`CydiaSubstrate.framework` 用 ElleKit 的 arm64 slice（供 sutuplus 依赖）。

## 一、仓库结构

```
.github/workflows/build.yml     macOS 云编译流程（GitHub Actions，手动触发）
tweaks/WXModMenu/               注入源码（WXModMenu.dylib）
  WXAntiRevoke / WXRevokeParser / WXLocate / WXMapVC / WXModSettingsVC / WXMenuInject / WXPref / WXThemeLoader
tests/test_revoke_parser.m      防撤回 XML 解析单测（Foundation，可在 macOS 跑）
scripts/extract_deb.py          无 dpkg 环境解包 deb
scripts/verify_ipa.py           产物结构 / Mach-O / 依赖 / 符号串校验
assets/sutuplus.deb             酸果主题插件（第三方）
assets/ellekit.deb              ElleKit（提供 CydiaSubstrate 兼容层）
assets/CydiaSubstrate-Info.plist
vendor/WCLocate/                定位 hook 参考源码（仅参考）
```

## 二、云编译步骤（不用装 Xcode）

1. 在 GitHub 新建一个仓库（Private 也可以），把本目录**全部文件**推上去（`downloads/` 里的 300MB IPA 不用上传，可删掉或 .gitignore）。
2. 打开仓库 **Actions** 页 → 选择 **Build injected WeChat IPA** → **Run workflow**。
   - 基础包默认用 `https://github.com/Taosky/unsigned-ipa-cn/releases/download/wechat_qy/WeChat_8.0.64_qy_HBB.ipa`；如需换包，在 `wechat_ipa_url` 填直链（要求该包 `ProtobufLite.framework` 通过 `@rpath/HBB.dylib` 加载插件，或主程序本身加载 `@executable_path/Frameworks/WXModMenu.dylib`）。
3. 等待 10~20 分钟（下载 312MB + 编译 + 签名）。成功后在该次运行页底部 **Artifacts** 下载 `WXModMenu-WeChat-ipa`，解压得到 `WXModMenu-WeChat.ipa` 和 `verify_report.md`。
4. 查看运行日志里 **Verify IPA** 步骤，应显示 `Result: PASSED` 且 Summary 无 FAIL。

## 三、注入方式说明

基础包自带一个未知的 `HBB.dylib`，由 `ProtobufLite.framework` 通过 `@rpath/HBB.dylib` 加载。本方案**直接用它做挂载点**：把编译出的 `WXModMenu.dylib` 覆盖写回 `Frameworks/HBB.dylib`，这样：

- 不修改主程序 Mach-O，不需要 insert_dylib，失败率低；
- 基础包原本的 HBB 模块不再被加载（避免未知网络模块与冲突）；
- 启动时 ProtobufLite 加载我们的 dylib，构造函数依次安装防撤回、伪定位、设置入口 hook，最后按需 dlopen 主题插件。

其他处理：注入 `Frameworks/sutuplus.dylib`；用 ElleKit 的 arm64 slice 生成 `Frameworks/CydiaSubstrate.framework/CydiaSubstrate`（含 Info.plist）；删除 `PlugIns`、`Watch`；`codesign --force --deep --sign -` 重新自签；zip 打包。

## 四、签名后安装

产物是**未签名 ad-hoc IPA**，需要你在 iOS 27 设备上自签安装（轻松签 / 爱思助手 / Sideloadly / 企业证书等任选，哪种能装用哪种）。安装包 bundle id 沿用基础包的 `com.tencent.qy.xin`，可与 App Store 正版微信共存，登录后是独立数据（不会迁移旧微信聊天记录）。首次运行需信任证书/描述文件。

> 若你的签名工具不支持 iOS 27，可换用仍支持的系统版本或 TrollStore 类方案（取决于设备系统与证书可用性）。

## 五、使用

- 入口：微信 →「我」→ 设置 / 更多 里的 **微信助手**（也出现在新建设置页顶部）。
- **启用主题（酸果）**：默认开启；关闭后重启微信生效。首次使用主题需在酸果插件界面导入主题包（本包只内置插件本体，不含主题素材）。切换开关后重启微信。
- **启用虚拟定位**：打开 →「选择位置」→ 搜索/拖动地图 →「确认此位置」；回到“微信助手”可设海拔。修改后重新进入朋友圈/附近的人即可。关闭后立即停止注入（需重进页面/重启微信恢复真实定位）。
- **开启防撤回**：默认开启，实时生效；关闭后回退微信原生撤回行为。
- 设置存储在 `WCLocate`（定位）与 `WXModMenu`（主题/防撤回）的偏好域。

## 六、已知限制与风险

- 需要自签证书，本方案不提供签名服务；每个签名有效期内重装需保留同一 bundle id 以保留数据。
- 主题插件 `sutuplus.dylib` 为第三方闭源二进制（6.3.2），与微信版本强绑定；换基础包版本可能导致主题失效或闪退，默认 8.0.64 已验证可加载依赖。
- 伪定位在微信内属 hook 注入；微信 2026-12 已公告打击虚拟定位类外挂，存在账号风控风险，建议仅本人小号或谨慎使用，不要同时开抢红包/自动操作类插件。
- 地图选点依赖系统 MapKit/CLGeocoder，国内网络可能搜索失败；失败时可拖动地图手动选点。
- 未包含：多开、抢红包、自动回复、气泡/字体以外的主题素材等。
- 未在真机完成实跑验证（本仓库在无 Xcode 的 Linux/Android 环境编写）；编译与产物校验以 Actions 日志为准。

## 七、本地测试（可选）

```bash
# macOS 上编译并运行解析单测
clang -fobjc-arc -fblocks -framework Foundation \
  tweaks/WXModMenu/WXRevokeParser.m tests/test_revoke_parser.m -o /tmp/test && /tmp/test

# 校验任何 IPA 产物（Linux/macOS 均可）
python3 scripts/verify_ipa.py WXModMenu-WeChat.ipa --report report.md
```
