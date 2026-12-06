# 用 TestFlight 在真机上玩

CI 里已经有打包上传 TestFlight 的任务（`.github/workflows/apple.yml` 的 `testflight`），有了开发者账号，按下面做一次就能用，以后每次一点就出新版。

## 一次性准备（约 30 分钟，加上苹果审核开发者账号的时间）

1. **开发者账号**：在 developer.apple.com 注册 Apple Developer Program（个人 99 美元/年）。
2. **记下 Team ID**：developer.apple.com → Membership，10 位字母数字。
3. **注册 App ID**：Certificates, Identifiers & Profiles → Identifiers → 新建，Bundle ID 用你定的前缀，比如 `com.你的名字.pulseling`。勾上：
   - HealthKit
   - App Groups（组名 `group.com.你的名字.pulseling.shared`）
   - 手表、小组件的 ID 会在第一次打包时自动建（`-allowProvisioningUpdates`），不用手动。
4. **App Store Connect 里建 App**：appstoreconnect.apple.com → 我的 App → 新建，选上面的 Bundle ID，名字 Pulseling。
5. **API 密钥**：App Store Connect → 用户和访问 → 集成 → App Store Connect API → 生成密钥（权限选 App 管理）。记下 Key ID 和 Issuer ID，下载 `.p8` 文件（只能下载一次）。
6. **放进 GitHub**：仓库 → Settings → Secrets and variables → Actions → New repository secret，建五个：

   | 名字 | 值 |
   |---|---|
   | `ASC_KEY_ID` | 第 5 步的 Key ID |
   | `ASC_ISSUER_ID` | 第 5 步的 Issuer ID |
   | `ASC_KEY_P8_BASE64` | `.p8` 文件的 base64（Windows PowerShell：`[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_XXXX.p8"))`） |
   | `APPLE_TEAM_ID` | 第 2 步的 Team ID |
   | `BUNDLE_PREFIX` | 第 3 步的前缀，比如 `com.你的名字.pulseling` |

   密钥只放在 GitHub Secrets 里，不要发到聊天里，也不要提交到仓库。

## 每次出新版

GitHub → Actions → apple → Run workflow → 勾上 testflight → Run。大约 15–20 分钟打包上传，苹果处理 10–30 分钟后，手机上的 TestFlight App 会提示更新（自己和团队内部测试不用审核）。

## 真机上要先做的

- **服务器跟上 App**：App 用到的新接口要先上线。在 `apps/server` 里 `pnpm deploy`（先迁移线上数据库再发布），活动配置有改动时再 `pnpm publish-config config/<文件>.json --remote`。需要先 `npx wrangler login`，或设置 `CLOUDFLARE_API_TOKEN`。
- **真机才能测的**：健康数据、手表配对、手腕震动、通知和睡前提醒、附近加好友雷达、换新手机保留宠物（iCloud 钥匙串）、Siri、控制中心按钮、桌面小组件、灵动岛。
