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
last_modified_at: 2026-12-20T00:20
created: 2026-12-20T00:13
---
> 这次升级的约束是**线上页面不能有可见变化**：部署从第三方 Action 加个人令牌换成官方 Pages Action，Ruby 3.2 → 3.4，Jekyll 4.3 → 4.4，主题不再把自己当 gem 加载，Sass 全部迁到模块系统。验证标准是**迁移前后编译出的 `main.css` 和三个皮肤 CSS 逐字节一致**，构建警告从 69 条降到 0。图片压缩没有直接改仓库，而是放进 Obsidian 同步脚本，最大的一张截图从 18MB 降到 1.6MB。域名迁移见 [给 GitHub Pages 博客换自定义域名]({% post_url 2026-12-19-custom-domain %})，最早的工作流见 [jekyll+obsidian 工作流]({% post_url 2023-12-20-jekyll-blog-deploy %})。

## 1. 部署流程：从 PAT 推分支到官方 Pages Action

### 1.1 旧流程的三个问题

[2023 年的工作流]({% post_url 2023-12-20-jekyll-blog-deploy %})用 `JamesIves/github-pages-deploy-action@releases/v3`，把 `_site` 推到 `gh-pages` 分支，再由 Pages 从这个分支发布。三年后它暴露了三个问题：Actions 日志里每次都有 Node 20 弃用警告；推分支要用一个个人访问令牌（PAT），**这个令牌权限覆盖 `repo`、`workflow`、`admin:org`、`delete:packages`，而且永不过期**；`gh-pages` 分支累积了 90 多页提交历史，仓库涨到 160MB 左右。

| | 旧流程 | 新流程 |
|---|---|---|
| 发布方式 | 推送 `gh-pages` 分支 | 上传 artifact，`deploy-pages` 直接发布 |
| 凭据 | 长期 PAT（secret） | Actions 自动签发的临时 `id-token` |
| 仓库历史 | 每次部署一次提交 | 不产生提交 |
| Pages Source | Deploy from a branch | GitHub Actions |

新流程是 `actions/checkout@v7` → `ruby/setup-ruby@v1` → `actions/configure-pages@v6` → `jekyll build` → `actions/upload-pages-artifact@v5` → `actions/deploy-pages@v5`，`permissions` 只要 `pages: write` 和 `id-token: write`。切换顺序要注意：**先把 Pages 的 build_type 改成 workflow，再推新 workflow**，切换期间线上保持上一个部署，不会中断。

### 1.2 新流程第一次构建失败：bigdecimal

新 workflow 第一次跑就失败了，报错是：

```
cannot load such file -- bigdecimal (LoadError)
  from .../gems/liquid-4.0.4/lib/liquid/standardfilters.rb:2
```

**Ruby 3.4 把 `bigdecimal` 从默认 gem 移成了 bundled gem，Liquid 4 还在直接 `require` 它**，本地是 Ruby 3.2 所以没发现。修法是在 `Gemfile` 里显式写 `gem "bigdecimal"`。部署失败期间线上一直是上一个版本，这也是 artifact 部署的好处：构建和发布是两个 job，构建失败根本不会走到发布。

### 1.3 撤销 PAT 前先查谁在用

部署不再需要 PAT 之后，我本来想直接撤销它，撤销前扫了一遍所有仓库的 secret 名：`gh api repos/<owner>/<repo>/actions/secrets`。**另外两个仓库也有同名的 `DEPLOY_TOKEN`**，其中一个的 release workflow 把它当 `GITHUB_TOKEN` 传给 `tauri-apps/tauri-action` 发布安装包。直接撤销会让那个仓库下次打 tag 时发布失败，而且不会有任何提前提示。所以先把两个仓库的 workflow 都改成 `secrets.GITHUB_TOKEN`（`permissions: contents: write` 已经够发布同仓库的 release），其中一个用新令牌跑通部署后，才撤销 PAT、删掉两个 secret。

## 2. Ruby 3.4 与依赖

### 2.1 一处固定版本

仓库根目录加了 `.ruby-version`，内容是 `ruby-3.4.13`。chruby 的 `auto.sh` 进目录时自动切换，CI 里 `ruby/setup-ruby` 写 `ruby-version: .ruby-version` 读同一个文件，**本地和 CI 的 Ruby 版本只在一处维护**。`Gemfile` 不再用 `gemspec`，直接列 `jekyll ~> 4.4` 和五个插件；`Gemfile.lock` 原来只有 `arm64-darwin-22` 一个平台，CI 在 Linux 上每次都要重新解析依赖，用 `bundle lock --add-platform x86_64-linux` 补上。Jekyll 4.4.1、sass-embedded 1.109、jekyll-seo-tag 2.9 都是这次一起升的。

### 2.2 编译 Ruby：zlib 链接到了 miniforge

`ruby-install ruby 3.4.13` 编译成功，装完 `bundle install` 却报错：

```
LoadError: dlopen(.../zlib.bundle): Library not loaded: @rpath/libz.1.dylib
  Reason: no LC_RPATH's found
```

`otool -L` 看 `zlib.bundle`，链接的是 `@rpath/libz.1.dylib`，版本 1.2.13，不是系统 zlib。顺着找下去，**`/usr/local/lib/` 里有一批几年前建的软链接，指向 miniforge 的库，链接器默认会搜这个目录**。换成干净环境（`env -i` 去掉 conda 变量）重编也没用，因为问题在链接器搜索路径，不在环境变量。最后显式指定 Homebrew 的库：

```bash
env -i HOME=$HOME PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin \
  ruby-install --no-install-deps ruby 3.4.13 -- \
  --with-opt-dir=/opt/homebrew/opt/zlib:/opt/homebrew/opt/openssl@3:/opt/homebrew/opt/libyaml \
  --with-zlib-dir=/opt/homebrew/opt/zlib --with-openssl-dir=/opt/homebrew/opt/openssl@3
```

有意思的是旧的 Ruby 3.2 也是同样的 `@rpath/libz` 链接，它能用纯属靠 dyld 的兜底搜索路径碰巧命中了 `/usr/local/lib`。[2023 年那篇]({% post_url 2023-12-20-jekyll-blog-deploy %})里"改用 Homebrew 的 openssl@1.1"的做法也过时了，openssl@1.1 早已停止维护，现在用 openssl@3。

### 2.3 清理旧版本前的验证

切换默认 Ruby 后要删 3.2 和 openssl@1.1，Homebrew 说 openssl@1.1 没有被任何东西依赖，**但 Homebrew 只知道自己装的包，Ruby 3.2 的 `openssl.bundle` 实际链接的就是它**。我用 `otool -L` 扫了约 3900 个可执行文件和动态库，确认只有 Ruby 3.2 在用，才卸载；openssl@1.1 已被 Homebrew 停用，卸载前先打包备份了 Cellar 目录。`/usr/local/lib` 的 miniforge 软链接里，177 个指向的文件早已不存在，连同 3 个 `libz` 一起删掉，剩下 300 个 OpenCV、ffmpeg 之类的仍有效，没法确认有没有 C++ 项目在用，就保留了。

## 3. 主题：解除对上游的依赖

### 3.1 仓库在把自己当主题 gem 加载

博客最早 fork 自 So Simple 主题，三年改下来差别已经很大，但 `Gemfile` 还是 `gemspec`，`_config.yml` 还有 `theme: jekyll-theme-so-simple` 和 `remote_theme`。**也就是说仓库通过根目录的 gemspec 把自己当成一个主题 gem 加载**，`remote_theme` 因为没装 jekyll-remote-theme 插件，一直是一行无效配置。这次删掉了 gemspec、CHANGELOG、Rakefile、`banner.js`、演示截图和 issue/PR 模板，`package.json` 也去掉了主题的名字和版本。`LICENSE` 保留，MIT 许可要求保留原作者的版权声明，README 里注明了来源。

### 3.2 前端库升级

jQuery 3.3.1 是 2018 年的版本，有三个公开的 XSS 漏洞（CVE-2019-11358、CVE-2020-11022、CVE-2020-11023），升到 3.7.1。Font Awesome 5.0.12 用的是 JS 版，加载后把 `<i>` 替换成 SVG，换成 6.7.2 的 CSS 版，两个都加了 SRI 哈希。**FA6 保留了 v5 的旧图标名，`fa-github-square`、`fa-rss-square` 这些写法不用改**。验证方式是新旧两版构建各起一个本地服务，用浏览器检查：4 个页脚图标都渲染为 `Font Awesome 6 Free`，smooth-scroll 和 lity 插件在两个版本里的加载状态完全一致，页面没有坏图。

## 4. Sass 模块化

### 4.1 用 sass-migrator，但它有好几个坑

主题有 60 个 SCSS 文件、约 5100 行、67 个 `@import`，Dart Sass 3.0 会移除 `@import`。我用官方的 `npx sass-migrator module`，前后试了五六轮才跑通，每次失败的原因都不一样：

| 现象 | 原因 | 处理 |
|---|---|---|
| 所有命令输出 "Nothing to migrate!" | `--load-path=_sass` 写法不生效 | 改成 `-I _sass` |
| 只改了 4 个入口文件，`_sass/` 里没动 | 通过加载路径找到的文件默认不迁移 | 把 `_sass/` 里的入口也作为参数传进去 |
| 解析报错 | Jekyll 入口文件开头有 `---` front matter | 迁移前去掉，迁移后加回来 |
| "multiple possible migrations" | `_functions.scss` 这类只做汇总的文件，在不同上下文里含义不同 | 先改成直接 import 具体文件，删掉汇总文件 |
| `!global isn't allowed for variables in other modules` | vendored 的 Breakpoint 库改别的模块的全局变量 | 换成自己写的 mixin |

**最省时间的做法是把所有前置修改写成一个脚本，每次失败都 `git reset --hard` 从头跑**，而不是在迁移了一半的文件上继续修。

### 4.2 Breakpoint 库和皮肤变量

Breakpoint 是 2010 年代的 Sass 库，大量依赖全局变量，不兼容模块系统。统计用法后发现主题只用到 `breakpoint($medium)` 和 `breakpoint($large)`，输出 `@media (min-width: 64em)` 和 `95.25em`，于是换成 `mixins/_breakpoint.scss` 里几行：`math.div($min-width, 16px) * 1em`。皮肤是另一个问题：`_skin.scss` 读的颜色变量来自调用它的皮肤文件，**模块系统里模块看不到调用方的变量**，所以把 23 个颜色声明成 `null !default`，三个皮肤文件改成 `@use "so-simple/skin" with ($accent-color: $accent-color, ...)` 显式传进去。

### 4.3 lighten() 的语义变了

迁移完 `main.css` 和默认皮肤已经逐字节一致，深色和浅色皮肤却多出了这种值：

```css
.copyright { color: hsl(0, 0%, 116.7647058824%) }
```

**迁移器把 `lighten($c, 25%)` 改成 `color.adjust($c, $lightness: 25%)`，旧的 `lighten()` 会把亮度封顶在 100%，新函数不会**，深色皮肤的浅色文字再加亮就溢出了。修法是在 `functions/_color.scss` 加一个 `lighten-clamped()`，先算剩余空间 `100% - color.channel($c, "lightness", $space: hsl)`，再取 `math.min`。之后再跑一遍 color 和 if-function 迁移器，四个 CSS 全部逐字节一致，构建警告 0 条。

## 5. 图片：压缩放进同步脚本

### 5.1 为什么不能直接压缩仓库里的图片

我一开始直接在仓库里把超过 1MB 的图片原地压缩了，72MB 降到 45MB。后来看同步脚本才发现问题：**脚本用 `filecmp.cmp(shallow=False)` 逐字节比对 Obsidian 附件和博客附件，不一致就覆盖**，下次同步会把压缩过的图片全部换回原图。所以压缩必须放在同步脚本里做，对发布的副本压缩，Obsidian 里的原图不动，而且输出要确定（同一张原图每次压出完全相同的字节），否则每次同步都会重写附件。

### 5.2 压缩策略和缓存

| 条件 | 处理 |
|---|---|
| 小于 1MB | 原样复制 |
| PNG ≥ 1MB | 长边缩到 2400px，8 bit，去元数据，`png:exclude-chunks=date,time`，最高压缩 |
| JPG ≥ 1MB | 先 auto-orient，长边 2400px，质量 85，去元数据 |
| 压缩后 PNG 仍 > 2MB | 转 WebP（质量 90），文章里的链接自动改成 `.webp` |
| 收益不到 10% | 保留原图 |

全部用 ImageMagick 实现；找不到 `magick` 或处理失败时退回原样复制，同步本身不会失败。Raycast 不加载登录 shell 的 PATH，所以脚本里写死了 Homebrew 的路径。**第一版每次同步都要重新编码所有大图，耗时从几秒涨到 71 秒**，后来加了按原图内容 SHA-256 的缓存（`~/Library/Caches/sync_homepage/images`），每张图只编码一次，同步回到 1 秒，两次运行的输出逐字节一致。改压缩参数时要把脚本里的 `OPTIMIZER_VERSION` 加一，否则会继续用旧缓存。

### 5.3 结果

最大的一张 3395×2121 的截图从 18MB 变成 1.5MB 的 WebP，PSNR 35.6dB，截图里的文字看不出差别；无损重压的 PNG 在同尺寸下和原图像素级一致，JPG 在质量 85 下 PSNR 约 38dB。6 张转了 WebP，压缩后最大的附件 1.6MB。同步脚本原有的 17 个回归测试全部通过，测试用的都是几十字节的假图片，低于 1MB 阈值，不会走到压缩分支。🤔 脚本从不删附件，旧的大 PNG 还躺在 `docs/attachment/` 里，等引用它们的文章都换成 WebP 后再手动清理。

## 6. 怎么保证"看不出变化"

### 6.1 构建产物对比

每一步改动都先在独立的 `git worktree` 里做，本地未提交的文章不受影响。改完后用旧版本和新版本各 `JEKYLL_ENV=production jekyll build` 一次，对比两份 `_site`：文件列表只少了被删除的主题文件；232 个 HTML 有差异，去掉 jQuery、Font Awesome、Disqus identifier 这几行预期改动后，**剩下的差异只有 `article:published_time` 这类构建时间戳**，而这类时间戳在任意两次构建之间本来就会变。CSS 则要求逐字节一致，这是 Sass 迁移唯一的验收标准。

### 6.2 浏览器检查

产物对比只能证明 HTML 和 CSS 没变，证明不了运行时行为，所以又起了两个本地服务（旧版、新版），用浏览器检查 jQuery 版本、插件是否挂载、图标字体是否加载、页面有没有坏图，两边结果一致才推送。上线后再用 `curl` 拉线上的 `main.css` 和本地基准比对，确认部署出来的就是验证过的那一份。**整次升级线上没有可见变化，变化都在构建链和仓库里**。
