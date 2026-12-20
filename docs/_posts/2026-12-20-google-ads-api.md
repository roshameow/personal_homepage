---
layout: post
title: Google Ads API 申请记录：Explorer 与 Basic 访问级别、品牌验证
categories:
  - tool
tags:
  - content
  - google-ads
  - oauth
  - gcp
last_modified_at: 2026-12-20T01:10
created: 2026-12-20T01:10
---
目标：为一个 Google Cloud 项目申请 Google Ads API 的 Basic 访问级别，供以后自动化报表和广告管理使用。整体流程分四步：启用 API（自动获得 Test）→ 申请 Explorer（一键）→ 完成 OAuth 品牌验证（应用首页、隐私政策、授权域名）→ 申请 Basic。最终 Explorer 和 Basic 都在提交后立即获批，品牌验证自动审核约 5 分钟通过，全程不需要 Google Ads 管理账号、开发者令牌或付费。

申请前需要准备：

1. **已在 Search Console 验证的域名**：品牌验证的授权域名必须由项目所有者验证过，这里用的是 [自定义域名]({% post_url 2026-12-19-custom-domain %}) 那篇里验证的 `roshameow.com` 网域资源；
2. **应用首页和隐私政策页面**：放在授权域名下，公开可访问；
3. **一个用户支持邮箱**：会显示在 OAuth 授权页上。

---

## 1. 访问级别（2026-12）

开发者令牌已于 2026-09-09 停用，访问级别改为按 Google Cloud 项目管理，不再需要 Google Ads 管理账号（MCC）。来源：[Access levels and permissible use](https://developers.google.com/google-ads/api/docs/api-policy/access-levels)、[Brand verification](https://developers.google.com/google-ads/api/docs/api-policy/brand-verification)。

| 级别 | 可访问账号 | 每日操作上限 | 获得方式 |
| :--- | :--- | :--- | :--- |
| Test | 测试账号 | 15,000 | 启用 `googleads.googleapis.com` 后自动获得 |
| Explorer | 测试账号与生产账号 | 生产账号 2,880，测试账号 15,000 | Google Ads API 概览页一键申请，多数自动批准 |
| **Basic** | 测试账号与生产账号 | 15,000 | 先完成品牌验证，再在概览页申请 |
| Standard | 测试账号与生产账号 | 不限 | 人工审核，约 10 个工作日，面向大公司与多用户工具 |

Explorer 不能调用的功能：账号创建与关联（`CustomerClientLinkService` 等）、用户管理、关键词规划（`KeywordPlanIdeaService` 等）、账单与付款。调用时返回 `AuthorizationError.DEVELOPER_TOKEN_NOT_APPROVED`。Basic 可使用全部功能。

---

## 2. 申请流程

```text
1. gcloud services enable googleads.googleapis.com --project=<项目>
   └─ 访问级别：Test

2. Cloud 控制台 → Google Ads API → 概览 → 升级访问权限级别 → 申请访问权限
   └─ 访问级别：Explorer（刷新页面后显示）

3. Google Auth Platform
   ├─ 开始：应用名称 / 用户支持邮箱 / 用户类型 External / 开发者联系邮箱 / 同意用户数据政策
   ├─ 品牌塑造：应用首页 / 隐私政策链接 / 已获授权的网域 → 保存
   ├─ 目标对象：发布应用 → 确认推送至生产模式（发布状态：正式版）
   └─ 品牌塑造 → 信息和摘要面板 → Verify branding → Publish branding

4. Google Ads API → 概览 → 升级访问权限级别（下一级：基本）→ 申请访问权限
   └─ 访问级别：Basic
```

---

## 3. 配置与踩坑全景

| 步骤 | 现象 | 原因 | 处理 |
| :--- | :--- | :--- | :--- |
| **创建项目** | `The project cannot be created because you have exceeded your allotted project quota.` | 账号的 Cloud 项目配额已用满。 | **复用闲置项目**，复用前逐项核对：<br>• `gcloud services list --enabled`、API 密钥、存储桶、服务账号、是否绑定结算；<br>• 审计日志：`gcloud logging read 'logName:"cloudaudit.googleapis.com%2Factivity"' --freshness=90d`；<br>• 近 30 天各 API 调用量：Cloud Monitoring 指标 `serviceruntime.googleapis.com/api/request_count`，按 `resource.label.service` 和响应码分组；<br>• 确认无使用后改名、启用 Ads API，关闭测试时遗留的 Vertex AI。 |
| **申请 Explorer** | 点击"申请访问权限"后页面没有变化 | 控制台先后弹出"更新您的重要联系人"和"配置 Gemini Cloud Assist"对话框，挡住了点击。 | 选"以后再提醒我"关闭弹窗后再点；概览页不会自动刷新，手动刷新后显示"探索者"。 |
| **用户支持邮箱** | 下拉框里只有账号邮箱 | 只能选择账号本身的邮箱或自己管理的 Google 群组，不能填转发地址。 | **新建 Google 群组**（`<名称>@googlegroups.com`）：<br>• 创建时需要人机验证；<br>• 创建向导里"谁可以发帖"只能选"群组成员"，创建后在群组设置 → 常规里把滑块改为"网络上的任何人"，保存后刷新确认；<br>• "谁可以查看会话""谁可以查看成员"保持"群组成员"。 |
| **开发者联系邮箱** | — | 只用于 Google 发送项目通知，不显示在授权页。 | 填账号邮箱。 |
| **应用首页位置** | 根域名不适合做首页 | 根域名当前 302 到博客首页，内容与应用无关。 | 授权域名填根域名 `roshameow.com`，其子域名均有效；首页与隐私政策放在 `blog.roshameow.com/ads-tool/`、`/ads-tool/privacy/`，不加入导航。 |
| **发布应用** | 目标对象页提示"如需发布应用，您必须在品牌页面中完成配置" | 发布状态从"测试"改为"正式版"前，品牌信息须已保存。 | 先在品牌塑造页保存首页、隐私政策、授权网域，再回目标对象页发布并确认推送至生产模式。 |
| **应用徽标** | 页面提示上传徽标后需要提交应用进行验证 | 外部且已发布的应用上传徽标会进入人工验证。 | 不上传徽标；服务条款链接为选填，也留空。 |
| **找不到验证按钮** | 品牌塑造页主区域没有"验证品牌"按钮；验证中心只显示"您的品牌未向用户显示" | 按钮在页面右上角"信息和摘要"（Information and summary）面板里。 | 打开面板 → Verify branding，显示 "This could take up to 5 minutes"；通过后提示 7 天内发布，点 Publish branding，状态变为 "verified and is being shown to users"。 |
| **申请 Basic** | 表单写明"申请此访问权限级别，即表示您同意提供在 Google Cloud 中输入的品牌信息，以便确定资格" | Basic 资格依据品牌验证结果判断。 | 提交后刷新即显示"基本"；页面写的审核时间为 10–15 个工作日，这次是即时批准。 |

---

## 4. 应用页面内容

| 页面 | 内容 |
| :--- | :--- |
| 首页 `/ads-tool/` | 应用名称（与 OAuth 应用名称一致）；用途：下载报表、调整出价/预算/最终到达网址/广告状态、按模板创建广告与关键词；只作用于开发者本人管理的账号，不对外提供服务；请求的 scope 为 `https://www.googleapis.com/auth/adwords`；链接隐私政策；联系邮箱 |
| 隐私政策 `/ads-tool/privacy/` | 访问的数据与 scope；用途限于报表与开发者发起的修改；令牌和报表只存放在开发者本人设备；不向第三方分享或出售；遵守 Google API Services User Data Policy（含 Limited Use）；在 `myaccount.google.com/permissions` 撤销授权；生效日期与联系方式 |

> [!TIP] 需要保留的配置
> Search Console 网域验证的 TXT 记录、`/ads-tool/` 两个页面、支持邮箱用的 Google 群组都是品牌验证的依据，删除后验证会失效。实际调用 API 还需要一个 Google Ads 账号（注册免费，投放广告时才绑定付款方式），以及在 Google Auth Platform → 客户端中创建桌面应用类型的 OAuth 客户端。

> [!SUMMARY] 时间线
> - **启用 API**：Test
> - **申请 Explorer**：提交后刷新即批准，生产账号每日 2,880 次
> - **品牌验证**：自动审核约 5 分钟通过，随后发布
> - **申请 Basic**：提交后即时批准，生产账号每日 15,000 次
