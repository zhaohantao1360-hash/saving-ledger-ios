# 存钱小账本（iOS）

一个 SwiftUI 写的存钱小 app：设目标、记每笔存入、看每天要存多少，还有几种存钱方法。

## 自动打包（GitHub Actions）

推送到 `main` 后，Actions 会在 macOS 环境里用 XcodeGen + xcodebuild 编译，并把未签名的
`SavingLedger.ipa` 作为 Actions 的产物（artifact）上传，名为 `SavingLedger-ipa`。

## 安装到 iPhone

1. 打开仓库的 Actions 页面，点最新一次「Build IPA」运行。
2. 页面下方 Artifacts 里下载 `SavingLedger-ipa`（是个 zip）。
3. 解压得到 `SavingLedger.ipa`。
4. 用你自己的签名工具（如轻松签、AltStore 等）对这个 ipa 签名，然后安装到 iPhone。

Bundle ID 是 `com.zhaohantao.savingledger`，显示名「存钱」。
