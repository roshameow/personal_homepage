---
layout: post
title: Jekyll 博客升级：官方 Pages Action、Ruby 3.4、Sass 模块化与同步时压缩图片
categories:
  - WebPage
tags:
  - content
  - jekyll
  - github-actions
  - ruby
  - sass
  - obsidian
last_modified_at: 2026-12-20T05:26
created: 2026-12-20T00:13
---
博客从 2023 年的 [jekyll+obsidian 工作流]({% post_url 2023-12-20-jekyll-blog-deploy %}) 一直沿用到现在，这次升级前存在四类问题：

1. **部署依赖长期令牌**：`JamesIves/github-pages-deploy-action@releases/v3` 用一个权限覆盖 `repo`、`workflow`、`admin:org`、永不过期的 PAT 推 `gh-pages` 分支，每次构建都有 Node 20 弃用警告；
2. **构建链版本过旧**：本地 Ruby 3.2，Jekyll 4.3.2，jQuery 3.3.1（有三个公开 XSS 漏洞），Font Awesome 5.0.12；
3. **仍然依赖上游主题**：仓库通过根目录的 gemspec 把自己当成 So Simple 主题 gem 加载，Sass 全部是 `@import`，构建有 69 条弃用警告；
4. **附件体积大**：`docs/attachment` 有 137MB，最大的一张截图 18MB。

升级的约束是线上页面没有可见变化，验收标准是**迁移前后编译出的 `main.css` 和三个皮肤 CSS 逐字节一致**。域名迁移单独记录在 [给 GitHub Pages 博客换自定义域名]({% post_url 2026-12-19-custom-domain %})。

---

## 1. 升级前后的构建链

```text
升级前
  Obsidian ──sync_homepage──> docs/_posts, docs/attachment（原图）
  push master ──> JamesIves v3 + DEPLOY_TOKEN(PAT) ──> 推送 gh-pages 分支 ──> Pages 从分支发布
  本地：Ruby 3.2.2 / Jekyll 4.3.2 / gemspec 自加载主题 / Sass @import

升级后
  Obsidian ──sync_homepage──> docs/_posts, docs/attachment（>1MB 压缩，>2MB PNG 转 WebP，按内容哈希缓存）
  push master ──> configure-pages ──> jekyll build ──> upload-pages-artifact ──> deploy-pages
                  （Pages Source = GitHub Actions，临时 id-token，不产生提交）
  本地 / CI：.ruby-version = ruby-3.4.13 / Jekyll 4.4.1 / Gemfile 直接列依赖 / Sass @use
```

| 项目 | 升级前 | 升级后 |
| :--- | :--- | :--- |
| 部署 Action | `JamesIves/github-pages-deploy-action@releases/v3` | `actions/configure-pages@v6` + `upload-pages-artifact@v5` + `deploy-pages@v5` |
| 部署凭据 | `DEPLOY_TOKEN`（classic PAT，无过期） | Actions 自动签发的 `id-token`，`permissions: pages: write, id-token: write` |
| Ruby | 3.2.2（本地）/ `'3.2'`（CI） | 3.4.13，本地与 CI 都读 `.ruby-version` |
| Jekyll / sass-embedded | 4.3.2 / 1.69.5 | 4.4.1 / 1.109.0 |
| 主题加载 | `gemspec` + `theme:` + `remote_theme:` | 仓库内直接维护，`LICENSE` 保留原作者版权 |
| 前端库 | jQuery 3.3.1，Font Awesome 5.0.12 JS | jQuery 3.7.1，Font Awesome 6.7.2 CSS，均带 SRI |
| Sass | 67 个 `@import`，69 条弃用警告 | `@use` / `@forward`，0 条警告 |
| 附件 | 原样复制，最大 18MB | 同步时压缩，最大 1.6MB |

---

## 2. 改动与踩坑全景

| 时期 / 提交 | 现象 (Symptom) | 根因 (Root Cause) | 处理方案 (Resolution) |
| :--- | :--- | :--- | :--- |
| **12-19**<br>`e731b77` | **部署警告与令牌风险**<br>每次构建有 Node 20 弃用警告；`gh-pages` 分支累积 90 多页提交，仓库约 160MB。 | **旧版第三方 Action 推分支发布**：<br>`releases/v3` 运行在 Node 20 上，推送需要 PAT，每次部署向 `gh-pages` 写一次提交。 | **换成官方 Pages Action**：<br>• 先用 `gh api -X PUT .../pages -f build_type=workflow` 切 Source，再推新 workflow，切换期间线上保持上一个部署；<br>• 部署完成后删除 `gh-pages` 分支（本地保留 `refs/backup/` 备份）及其部署分支规则。 |
| **12-19**<br>`597432d` | **新 workflow 首次构建失败**<br>`cannot load such file -- bigdecimal (LoadError)`<br>`from .../liquid-4.0.4/lib/liquid/standardfilters.rb:2` | **Ruby 3.4 的 bundled gem 变化**：<br>`bigdecimal` 不再是默认 gem，Liquid 4 仍直接 `require`；本地是 Ruby 3.2，未复现。 | **`Gemfile` 显式加 `gem "bigdecimal"`**：<br>• 构建与发布分为两个 job，构建失败不会进入发布，失败期间线上为上一个版本。 |
| **12-19**<br>`e731b77` | **`Gemfile.lock` 只有一个平台**<br>CI 在 Linux 上每次重新解析依赖。 | 锁文件 `PLATFORMS` 只有 `arm64-darwin-22`。 | `bundle lock --add-platform x86_64-linux arm64-darwin`。 |
| **12-19**<br>`e731b77` | **仓库把自己当主题 gem 加载**<br>`_config.yml` 同时有 `theme: jekyll-theme-so-simple` 和 `remote_theme: mmistakes/so-simple-theme`。 | **fork 主题时遗留的结构**：<br>`Gemfile` 里的 `gemspec` 指向根目录的主题 gemspec；未安装 jekyll-remote-theme，`remote_theme` 不生效。 | **解除上游依赖**：<br>• `Gemfile` 改为直接列 `jekyll ~> 4.4` 和 5 个插件；<br>• 删除 gemspec、CHANGELOG、Rakefile、`banner.js`、演示截图、issue/PR 模板；<br>• `package.json` 去掉主题名与版本，`LICENSE`（MIT）保留。 |
| **12-19**<br>`e731b77` | **前端库版本过旧**<br>jQuery 3.3.1（CVE-2019-11358、CVE-2020-11022、CVE-2020-11023）；Font Awesome 5.0.12 用 JS 把 `<i>` 替换为 SVG。 | 主题自带版本，未随上游更新。 | **jQuery 3.7.1，Font Awesome 6.7.2 CSS，加 SRI**：<br>• FA6 保留 v5 旧图标名，`fa-github-square` 等写法不变；<br>• 新旧构建各起本地服务对比：页脚 4 个图标字体为 `Font Awesome 6 Free`，smooth-scroll 与 lity 加载状态一致，无坏图。 |
| **12-19**<br>`a00d17b` | **`sass-migrator` 输出 "Nothing to migrate!"** | **加载路径参数写法**：<br>`--load-path=_sass` 不生效且不报错。 | 改为 `-I _sass`。 |
| **12-19**<br>`a00d17b` | **只迁移了 4 个入口文件，`_sass/` 未改动** | **迁移器默认不迁移通过加载路径找到的文件**。 | 把 `_sass/so-simple.scss`、`_content.scss`、`_archives.scss` 也作为入口参数传入。 |
| **12-19**<br>`a00d17b` | **入口文件解析失败** | Jekyll 入口文件开头有 `---` front matter。 | 迁移前去掉 front matter，迁移后加回。 |
| **12-19**<br>`a00d17b` | **"multiple possible migrations for _yiq.scss / _functions.scss"** | **同一文件在不同上下文含义不同**：<br>• `_yiq.scss` 读取 `_variables.scss` 的 `$yiq-*`，皮肤文件先 import functions 再 import variables；<br>• `_functions.scss`、`_mixins.scss` 只做汇总。 | **迁移前消除歧义**：<br>• 4 个 `$yiq-*` 变量移入 `_yiq.scss`；<br>• 调用方改为直接 import 具体文件，删除两个汇总文件；<br>• 所有前置修改写成一个脚本，每次失败 `git reset --hard` 后从头运行。 |
| **12-19**<br>`a00d17b` | **`!global isn't allowed for variables in other modules`** | **vendored Breakpoint 库依赖跨模块全局变量**。 | **替换为 `mixins/_breakpoint.scss`**：<br>• 主题只用到 `breakpoint($medium)`、`breakpoint($large)`；<br>• 实现为 `@media (min-width: math.div($min-width, 16px) * 1em)`，输出 `64em`、`95.25em`，与原库一致。 |
| **12-19**<br>`a00d17b` | **皮肤编译报 `Undefined variable`** | **模块看不到调用方的变量**：<br>`_skin.scss` 读取的 23 个颜色变量定义在 `assets/css/skins/*.scss` 中。 | **改为模块配置**：<br>• `_skin.scss` 声明 23 个 `null !default`；<br>• 三个皮肤改为 `@use "so-simple/skin" with ($accent-color: $accent-color, ...)`。 |
| **12-19**<br>`a00d17b` | **深色/浅色皮肤 CSS 与基准不一致**<br>`.copyright { color: hsl(0, 0%, 116.7647058824%) }` | **`lighten()` 迁移后语义变化**：<br>迁移器把 `lighten($c, 25%)` 改为 `color.adjust($c, $lightness: 25%)`；旧函数把亮度封顶在 100%，新函数不封顶。 | **`functions/_color.scss` 新增 `lighten-clamped()`**：<br>• 加亮量取 `math.min($amount, 100% - color.channel($c, "lightness", $space: hsl))`；<br>• 替换 8 处调用后，再运行 color、if-function 迁移器；<br>• 4 个 CSS 与基准逐字节一致，警告 0 条。 |
| **12-19**<br>`e731b77`<br>`2e1126f` | **仓库内压缩的图片会被同步覆盖**<br>在仓库里原地压缩后（72MB → 45MB），下次同步会恢复成原图。 | **同步脚本逐字节比对附件**：<br>`filecmp.cmp(shallow=False)` 发现内容不同即用 Obsidian 原图覆盖。 | **压缩移入同步脚本 `sync_homepage.sh`**：<br>• 只处理发布副本，Obsidian 原图不变；<br>• 输出确定（PNG 加 `png:exclude-chunks=date,time`），同一原图每次输出相同字节；<br>• 规则见第 3 节。 |
| **12-19** | **加入压缩后同步耗时 71 秒** | 每次同步重新编码所有大于 1MB 的图片。 | **按原图 SHA-256 缓存编码结果**：<br>• 缓存目录 `~/Library/Caches/sync_homepage/images`，同步耗时 1 秒；<br>• 冷缓存与热缓存两次输出 297 个文件逐字节一致；<br>• 修改压缩参数时递增脚本中的 `OPTIMIZER_VERSION`。 |
| **12-19** | **其他仓库共用同一个 PAT**<br>撤销前扫描 `gh api repos/<owner>/<repo>/actions/secrets`，另有两个仓库存在 `DEPLOY_TOKEN`。 | 其中一个仓库的 release workflow 把它作为 `GITHUB_TOKEN` 传给 `tauri-apps/tauri-action`。 | **先改调用方再撤销**：<br>• 两个仓库改为 `secrets.GITHUB_TOKEN`（已有 `permissions: contents: write`）；<br>• 其中一个部署用新令牌运行成功后，撤销 PAT 并删除两个 secret。 |
| **12-19**<br>`518a4bf` | **Ruby 3.4.13 安装后 `require "zlib"` 失败**<br>`Library not loaded: @rpath/libz.1.dylib`<br>`Reason: no LC_RPATH's found` | **链接器在 `/usr/local/lib` 找到 miniforge 的 libz**：<br>该目录有一批指向 miniforge 的软链接；`env -i` 清空 conda 环境变量后重编，结果相同。 | **显式指定 Homebrew 库**：<br>• `--with-opt-dir=/opt/homebrew/opt/zlib:/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml`；<br>• `--with-zlib-dir`、`--with-openssl-dir` 同样指向 Homebrew；<br>• 重编后 `otool -L zlib.bundle` 显示 `/opt/homebrew/opt/zlib/lib/libz.1.dylib`。 |
| **12-19**<br>`518a4bf` | **本地与 CI 的 Ruby 版本分别维护** | CI 写死 `ruby-version: '3.4'`，本地由 `.zshrc` 默认版本决定。 | **仓库加 `.ruby-version`（`ruby-3.4.13`）**：<br>• chruby `auto.sh` 进入目录自动切换；<br>• CI 改为 `ruby-version: .ruby-version`。 |
| **12-19** | **openssl@1.1 显示无依赖，实际被使用**<br>`brew uses --installed openssl@1.1` 为空。 | **Homebrew 只统计自身安装的包**：<br>Ruby 3.2.2 的 `openssl.bundle` 链接 `/opt/homebrew/opt/openssl@1.1/lib/libssl.1.1.dylib`。 | **先扫描再卸载**：<br>• `otool -L` 扫描约 3900 个可执行文件与动态库，确认只有 Ruby 3.2.2 及其 gem 引用；<br>• 默认 Ruby 改为 3.4.13 后卸载 3.2.2 与 openssl@1.1，卸载前打包备份 Cellar 目录；<br>• `/usr/local/lib` 中 177 个目标已不存在的软链接和 3 个 `libz` 软链接删除，其余 301 个保留。 |
| **12-20** | **已打开的终端报 `chruby: unknown Ruby: ruby-3.4.13`**<br>随后 `bundle` 落到 `/System/Library/Frameworks/Ruby.framework/Versions/2.6`。 | **chruby 在 shell 启动时扫描 `~/.rubies`**：<br>终端在安装 3.4.13 前打开，`RUBIES` 列表中没有新版本，原先的 3.2.2 已删除。 | 在该终端执行 `exec zsh`，或新开终端。 |
| **12-20** | **本地预览 `'/personal_homepage/' not found`** | 换域名后 `baseurl` 为空，书签仍是旧路径。 | 访问 `http://127.0.0.1:4000/`。 |
| **12-20**<br>`a7f0991` | **本地预览持续报 `/favicon.ico`、`/apple-touch-icon.png`、`/apple-touch-icon-precomposed.png` 404** | **只有一行 `rel="shortcut icon"` 指向 `docs/images/logo.ico`**：<br>浏览器默认请求根目录 `/favicon.ico`，Safari 另外请求两个 apple-touch-icon。 | **由 `docs/images/logo.svg` 生成根目录图标**：<br>• `favicon.ico`（16/32/48）、`apple-touch-icon.png` 与 `-precomposed.png`（180×180，白底）；<br>• `head-custom.html` 改为 `rel="icon"`（ico + svg）与 `rel="apple-touch-icon"`。 |
| **12-20**<br>`b5147fe` | **文章代码块中的 `page.url` 模板被渲染成实际网址** | `_config.yml` 为 `liquid: error_mode: strict`，同步脚本只给 `ruby` 代码块加 `raw`。 | 代码块外层手动加 Liquid 的 `raw` / `endraw` 标签对。 |
| **12-20**<br>`b5147fe` | **文章间链接在页面上为 `href="2026-12-19-blog-upgrade.md"`** | `[标题](文件名.md)` 不经过同步脚本转换，Jekyll 原样输出。 | 改用 Obsidian 双链（双中括号内写文件名，竖线后写显示文字），同步脚本转为 `post_url`，生成 `/webpage/<slug>/`。 |
| **12-20**<br>`ce490a2` | **文章表格中的金额显示为公式**<br>单元格里的 `$11.17 / 续费 $11.17` 显示为斜体的 `11.17/续费11.17`。 | 博客启用了 MathJax，同一段内两个 `$` 之间的内容被当作行内公式。 | 金额写成“11.17 美元”。 |
| **12-20**<br>`ce490a2` | **表格单元格代码中的竖线拆出多余的列**<br>转义成反斜杠加竖线后，反斜杠显示在页面上。 | kramdown 表格以竖线分列；代码 span 内的反斜杠原样保留。 | 改用 HTML `<code>` 标签，竖线写成 <code>&amp;#124;</code>。 |
| **12-20**<br>`0b5c94f` | **本地预览日志出现 ERROR**<br>`Errno::ECONNRESET: Connection reset by peer @ io_fillbuf`<br>`webrick-1.9.2/lib/webrick/httpserver.rb:82:in 'IO#eof?'` | **浏览器重置空闲的 keep-alive 连接**：<br>关闭、刷新或切换标签页时，浏览器直接重置连接；WEBrick 在 `sock.eof?` 处等待下一个请求时抛出异常，由 `rescue StandardError` 记为 ERROR。此时没有正在处理的请求。 | **`_plugins/webrick_quiet_disconnect.rb`**：<br>• `WEBrick::BasicLog#error` 跳过 `ECONNRESET`、`ECONNABORTED`、`EPIPE`，其余错误照常记录；<br>• 复现方法：发送 keep-alive 请求后以 `SO_LINGER=0` 关闭连接；不加载插件记录 1 次，加载后 2 次均不记录；<br>• 需重启 `jekyll serve` 生效，`jekyll build` 不使用 WEBrick。 |

---

## 3. 同步脚本的图片规则

| 条件 | 处理 | 输出 |
| :--- | :--- | :--- |
| 小于 1MB，或非 PNG/JPG | 原样复制 | 原文件 |
| PNG ≥ 1MB | 长边缩至 2400px，8 bit，`-strip`，`png:compression-level=9` | 同名 PNG |
| JPG ≥ 1MB | `-auto-orient`，长边 2400px，质量 85，`-strip`，渐进式 | 同名 JPG |
| 重新编码后 PNG 仍 > 2MB | 质量 90，`webp:method=6` | 同名 `.webp`，文章链接改为 `.webp` |
| 体积减少不足 10% | 保留原图 | 原文件 |
| 找不到 `magick` 或编码失败 | 原样复制，不缓存失败结果 | 原文件 |

- `magick` 路径依次查找 `PATH`、`/opt/homebrew/bin`、`/usr/local/bin`（Raycast 不加载登录 shell 的 PATH）；`SYNC_HOMEPAGE_OPTIMIZE_IMAGES=0` 关闭压缩。
- WebP 文件名与 Obsidian 附件目录中已有文件冲突时不转换。
- 结果：6 张转为 WebP，最大一张 3395×2121 截图 18MB → 1.5MB，PSNR 35.6dB；PNG 重压在同尺寸下与原图像素一致；JPG PSNR 约 38dB。
- 原有 17 个回归测试通过（测试图片均小于 1MB，不进入压缩分支）。同步脚本不删除附件，旧的大 PNG 仍在 `docs/attachment/` 中。

---

## 4. 验证方式

| 检查项 | 方法 | 结果 |
| :--- | :--- | :--- |
| 未提交的文章不受影响 | 改动在独立 `git worktree` 中进行，只提交改动文件；同步本地分支时 `git stash` → `merge --ff-only` → `stash pop` | 41 个未提交文件保持不变 |
| HTML 差异 | 新旧版本各 `JEKYLL_ENV=production jekyll build`，对比 `_site` | 232 个 HTML 有差异，排除 jQuery、Font Awesome、Disqus identifier 后只剩构建时间戳 |
| CSS 差异 | `cmp` 对比 `main.css` 与 `skins/{default,dark,light}.css` | 4 个文件逐字节一致 |
| 运行时行为 | 新旧构建各起一个本地服务，浏览器检查 jQuery 版本、插件、图标字体、坏图 | 两边一致 |
| 线上结果 | `curl` 线上 `main.css` 与本地基准比对；`gh run watch --exit-status` | 一致；部署成功 |
| 本地环境 | 新开 `zsh -i` 执行 `ruby -v`、`bundle -v` 与 `jekyll build` | Ruby 3.4.13，Bundler 2.4.21，构建成功 |

> [!TIP] 恢复
> 删除的 Ruby 3.2.2 与其 gem 在废纸篓中；openssl@1.1 的 Cellar 备份、`/usr/local/lib` 软链接恢复脚本和修改前的 `.zshrc` 放在同一个清理备份目录。同步脚本修改前的版本为 `sync_homepage.sh.bak-20261219`，`gh-pages` 分支备份为本地 ref `refs/backup/gh-pages-20261219`。

> [!SUMMARY] 提交记录
> - **12-19 `e731b77`**：官方 Pages Action，Jekyll 4.4.1，解除上游主题依赖，jQuery / Font Awesome 升级，Disqus identifier 固定，附件原地压缩
> - **12-19 `597432d`**：补 `bigdecimal`，Ruby 3.4 构建通过
> - **12-19 `2e1126f`**：同步脚本生成的 6 张 WebP
> - **12-19 `a00d17b`**：Sass 模块化，CSS 逐字节一致，警告 0 条
> - **12-19 `518a4bf`**：`.ruby-version` 固定 Ruby 3.4.13，CI 读取同一文件
> - **12-20 `a7f0991`**：根目录 favicon 与 apple-touch-icon
> - **12-20 `0b5c94f`**：`jekyll serve` 不再记录客户端断开连接的 ERROR
