# 存钱小账本（iOS / iPadOS v2）

SwiftUI + Swift Charts 写的存钱小账本，iPhone 与 iPad 通用（iOS 16.0 及以上），零第三方依赖。

## v2 功能

- **总览**：全部目标合计、本月净存入、连续存钱天数；目标切换条、目标进度、剩余天数、每天/每周/每月需存金额、预计达成日期；记一笔（存入/取出、快捷金额、分类、日期补记、备注）；按月分组流水，支持搜索、按类型/目标筛选，点记录编辑，删除后 5 秒内可撤回；目标达成有庆祝动效。
- **统计**：本月净存入、本周存入、连续存钱天数、累计记录、当前目标预计达成 5 张指标卡；Swift Charts 近 6 个月「存入 vs 净存入」柱状图与累计存钱曲线；分类构成横条。
- **挑战**：52 周存钱法（¥10–¥520，共 ¥13,780）交互格子、365 天存钱法（可配置抽取范围 + 每日随机抽取 + 365 格进度）；「打卡自动记一笔存入」开关两处共用，取消打卡会同时移除关联记录；存钱方法卡片 + 今日一句。
- **我的**：新建/编辑/归档/恢复/删除/重置目标，自定义快捷金额（最多 6 个），JSON 备份导出/导入（支持本 App、网页版 v2 及 v1 旧格式，导入先校验并确认覆盖），CSV 导出（UTF-8 BOM），二次确认清空数据。
- **iPad 适配**：iPad 上自动切换为侧边栏 + 详情布局、两栏卡片（总览、统计、挑战、我的），限制最大阅读宽度；iPhone 上保持底部标签栏单列布局。Info.plist 已声明 iPad 四方向支持与文件共享。

## 数据兼容与迁移

- v1（`saving-ledger-state-v1`，UserDefaults JSON）首次启动自动迁移到 v2（`saving-ledger-v2`），目标、初始金额、每笔记录原样保留；v1 键不删除，留作退路。
- v2 数据格式与 `saving-ledger-web` v2 一致：`goals / activeGoalId / records / settings / challenges / meta`，JSON 导出包为 `{ app, version, exportedAt, data }`，可以在网页版与 iOS 之间互相导入。
- v2 数据读取失败时会先把原文另存到 `saving-ledger-v2-corrupt`，再回退到 v1 或默认值，不会静默丢数据。
- 导入前会自动把当前数据另存到 `saving-ledger-v2-preimport`；清空数据前另存到 `saving-ledger-v2-last-before-clear`。

## 自动打包与发布（GitHub Actions）

推送到 `main`（或推送 `v*` 标签）后，Actions 会在 macOS 环境里用 XcodeGen + xcodebuild 编译未签名包，并：

1. 打包 `SavingLedger.ipa`，上传为 Actions 产物 `SavingLedger-ipa`（zip）；
2. 自动创建/更新 GitHub Release（标签 `v2.0.0`），把 `SavingLedger.ipa` 直接挂到 Releases 页面，点开即可下载。

> 说明：第 2 步所需的 `permissions: contents: write` 与 Release 步骤已写在 `ci/ios-workflow-v2.yml`。当前 `.github/workflows/ios.yml` 还是只上传 artifact 的版本（当前使用的 GitHub App 令牌没有 `workflows` 权限，无法直接修改 `.github/workflows/` 下的文件）。在 GitHub 网页把 `ci/ios-workflow-v2.yml` 的内容覆盖到 `.github/workflows/ios.yml` 并提交（或给该 GitHub App 开通 Workflows 读写权限），之后的推送就会自动更新 Release；在此之前，Releases 页面上的 `v2.0.0` 附件是手动挂上去的。

## 安装到 iPhone / iPad

1. 打开仓库 Releases 页面，下载最新版的 `SavingLedger.ipa`（或到 Actions 运行页 Artifacts 下载 `SavingLedger-ipa` 再解压）。
2. 用你自己的签名工具（轻松签、AltStore、SideStore 等）对 ipa 签名。
3. 签名后安装到 iPhone 或 iPad。首次打开如提示「未受信任的开发者」，到「设置 → 通用 → VPN 与设备管理」里信任证书。
4. 数据只保存在本机（UserDefaults），不自动同步 iCloud；换设备或删 App 前先在「我的 → 备份与导出」导出 JSON 备份。

Bundle ID 是 `com.zhaohantao.savingledger`，显示名「存钱」，版本 2.0.0 (2)。
