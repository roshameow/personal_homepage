---
layout: post
title: 给 GitHub Pages 博客换自定义域名：注册商选择、子域名规划与 HTTPS
categories:
  - WebPage
tags:
  - content
  - jekyll
  - cloudflare
  - dns
  - github-pages
  - https
last_modified_at: 2026-12-20T00:20
created: 2026-12-20T00:13
---
> 博客从 `roshameow.github.io/personal_homepage` 迁到 `blog.roshameow.com`。**一个 `.com` 域名每年 $11.17，DNS、HTTPS 证书、跳转规则全部免费**；主站 `roshameow.com` 暂时 302 到博客，留给以后的个人网站，旧地址由 GitHub 自动 301 到新地址。换域名真正要处理的不是 DNS，而是挂在旧网址上的东西：评论线程、搜索收录、自建服务的证书和限流。博客本身的升级见 [Jekyll 博客升级]({% post_url 2026-12-19-blog-upgrade %})，最早的部署流程见 [jekyll+obsidian 工作流]({% post_url 2023-12-20-jekyll-blog-deploy %})。

## 1. 域名：注册商与名字

### 1.1 注册商：看续费价，不看首年价

**同一个 `.com`，首年价差别不大，真正拉开差距的是续费价。** 个人网站最常被推荐的三家注册商，定价思路完全不同：Cloudflare 按注册局成本价卖、不加价；Porkbun 接近成本价；Namecheap 首年便宜，利润在续费里。我查价格时（2026-12）的情况如下：

| 注册商 | `.com` 首年 | `.com` 续费 | WHOIS 隐私 | 附带条件 |
|---|---|---|---|---|
| **Cloudflare Registrar** | $11.17 | $11.17 | 免费 | DNS 必须托管在 Cloudflare |
| Porkbun | $11.81 | $11.81 | 免费 | 无 |
| Namecheap | 有促销 | $16–20 | 免费 | 无 |

DNS 必须托管在 Cloudflare 这个条件对我反而是好事：免费套餐不限域名数量、不限子域名数量、不限查询次数，跳转规则和代理也都在里面。**最后选了 Cloudflare，一年 $11.17，打开自动续费，除此之外没有其他费用**。`.io`、`.ai` 这类后缀续费一年 $50–80 起，个人站没有必要。

### 1.2 名字：不用真名，先查 RDAP

域名会出现在每个子域名里，也会被 WHOIS、证书透明度日志长期记录，所以我不想用真名，直接用了 GitHub ID。查一个名字有没有被注册，最直接的是注册局的 RDAP 接口：`.com` 查 `https://rdap.verisign.com/com/v1/domain/<名字>.com`，**返回 404 就是没被注册，200 就是已被注册**。其他后缀走 `https://rdap.org/domain/<名字>.<后缀>`，但 `.me`、`.io`、`.cc` 这类国家后缀的 RDAP 支持不完整，返回 404 不一定可注册，最后还是以注册商搜索页为准。我顺手批量查了一串同风格的变体，`.com` 基本都空着，选名字主要看好不好念、拼写会不会被听错。

## 2. 子域名规划：主站留空，博客单独放

### 2.1 为什么博客不放主站

**博客文章的网址只想改这一次。** 如果现在把博客放在 `roshameow.com`，以后做更完整的个人网站时，博客又得搬到子域名，所有文章网址会再变一次，外链和搜索收录都要再跳一次。所以一开始就把博客放到 `blog.` 下，主站留空：

| 地址 | 内容 | 托管 |
|---|---|---|
| `blog.roshameow.com` | 博客 | GitHub Pages |
| `roshameow.com`、`www.` | 暂时 302 到 blog | Cloudflare Redirect Rule |
| `<服务>.roshameow.com` | 家里 Mac mini 上的 Web 服务 | 云服务器 nginx 转发 |
| 以后的项目 | 静态项目各占一个子域名 | GitHub Pages，一个仓库绑一个 |

GitHub Pages 一个仓库只能绑一个自定义域名，也不支持通配符记录，所以以后的静态项目都是一个仓库加一条 CNAME。子域名本身不收费，这种规划的成本只是多几条 DNS 记录。

### 2.2 主站跳转：`AAAA 100::` 占位加 Redirect Rule

Cloudflare 的跳转规则只对开了代理（橙色云）的记录生效，可主站暂时没有任何服务器可指。官方的做法是加一条指向 `100::` 的 `AAAA` 记录并开代理，**`100::` 是 IPv6 的丢弃地址，请求在 Cloudflare 边缘就被规则截下，不会真的发到这个地址**。规则写在 Rules → Redirect Rules：

```
条件：(http.host in {"roshameow.com" "www.roshameow.com"})
目标：concat("https://blog.roshameow.com", http.request.uri.path)
状态码：302，保留 query string
```

这里刻意用 302 而不是 301：301 会被浏览器长期缓存，以后主站上线时，访问过的人还会被缓存带去博客。测试结果 `https://www.roshameow.com/docs/x?a=1` 会跳到 `https://blog.roshameow.com/docs/x?a=1`，路径和参数都保留。以后做主站，只要删掉这条规则、把两条 `100::` 换成真实记录。

## 3. GitHub Pages 绑定

### 3.1 三处配置要一致

**仓库里的 `CNAME` 文件、Pages 设置里的 Custom domain、`_config.yml` 里的 `url`/`baseurl`，三处要一起改。** 我的博客原来是项目站点，挂在 `/personal_homepage` 子路径下，所以 `baseurl` 也要从 `"/personal_homepage"` 改成 `""`，否则 CSS 和站内链接都会多一层路径。DNS 只需要一条 `blog CNAME <用户名>.github.io`，并且必须是 DNS only（灰色云）：开了代理，GitHub 看不到真实解析，签发 Let's Encrypt 证书会失败。证书签发后再打开 Enforce HTTPS，Pages 设置页长时间显示 "DNS Check in Progress" 也不用管，那里没有可以操作的按钮，它会自己转成成功。

### 3.2 旧链接与子域名接管

绑定自定义域名后，**GitHub 会把 `roshameow.github.io/personal_homepage/...` 自动 301 到 `blog.roshameow.com/...`，路径一一对应**，所以已有的外链和收录都不会失效，我抽查了几篇旧文章确认过。另外一步容易被忽略：在账号的 Settings → Pages → Verified domains 里验证根域名，GitHub 会给一条 `_github-pages-challenge-<用户名>` 的 TXT 记录。验证之后，只有我的账号能把这个域名和它的子域名挂到 Pages 上；不验证的话，一旦某个子域名的 CNAME 还在、仓库却删了，别人可以建同名配置把子域名接管过去。

## 4. 自建服务的子域名：HTTPS 与限流

### 4.1 流量路径：反向隧道加 nginx

家里 Mac mini 上跑着一个只监听 `127.0.0.1` 的 Web 服务，原本就通过一台云服务器对外：Mac mini 用 `ssh -N -R` 把本地端口反向映射到云服务器，云服务器上的 nginx 再把 80 端口转给这个隧道端口。换域名时这条链路完全不用动，**只需要一条 A 记录指向云服务器**，nginx 那边配置的是 `default_server`，什么域名进来都能接。

```mermaid
flowchart LR
    U["浏览器"] -->|"https://<服务>.roshameow.com"| N["云服务器 nginx :443"]
    N -->|"proxy_pass 127.0.0.1:隧道端口"| T["SSH 反向隧道"]
    T --> M["Mac mini 本地服务 127.0.0.1"]
```

### 4.2 不能开 Cloudflare 代理：按 IP 限流会失效

最省事的 HTTPS 方案是给这条记录开 Cloudflare 代理，证书由 Cloudflare 提供，服务器一行不改。但我的 nginx 配置了按访问者 IP 的限流（API 每秒 2 次），**开代理后 nginx 看到的 `$remote_addr` 全变成 Cloudflare 的出口 IP，所有访问者会挤在同几个 IP 的额度里，正常用户反而会被拒**。要开代理就得同时配 `set_real_ip_from` 加 Cloudflare 的 IP 段，改动面更大，所以我选择 DNS only，在服务器上自己签证书。

### 4.3 certbot 卡在点文件规则上

用 certbot 的 webroot 方式签 Let's Encrypt 证书，第一次就会失败，原因在 nginx 原有的一条安全规则：`location ~ (^|/)\. { return 404; }`，**所有以点开头的路径都返回 404，`/.well-known/acme-challenge/` 也被挡住了**。解决办法是加一个优先级更高的前缀匹配：

```nginx
location ^~ /.well-known/acme-challenge/ {
    root /var/www/letsencrypt;
    default_type text/plain;
}
```

`^~` 前缀匹配命中后不再检查正则，所以只放行验证目录，其他点文件仍然 404。签完证书后，在原来的 server 块里直接加 `listen 443 ssl` 和证书路径，HTTP 和 HTTPS 共用同一套路由和限流；续期用 certbot 自带的 systemd timer，加 `--deploy-hook "systemctl reload nginx"`，`certbot renew --dry-run` 验证通过。云防火墙补开 443，只作用于这台机器的网络标签。HTTP 没有强制跳 HTTPS，避免老客户端的 POST 请求被重定向打断。

## 5. 搜索收录与评论迁移

### 5.1 Search Console 用网域资源，手动加 TXT

**Search Console 选"网域"资源而不是"网址前缀"，一次验证覆盖所有子域名**，以后的主站和其他子域名都不用再验证。验证时页面默认推荐"授权 Google 访问 Cloudflare"自动完成，这会让 Google 长期持有改 DNS 的权限，我改选"任何 DNS 提供商"，手动加一条 `google-site-verification=...` 的 TXT。验证通过后提交 `https://blog.roshameow.com/sitemap.xml`（jekyll-sitemap 生成），页面显示"已成功提交"。这条 TXT 和 GitHub 的那条一样，删了验证就会失效。

### 5.2 Disqus：identifier 跟着网址变，旧评论会消失

这是换域名里最隐蔽的一个坑。主题的 Disqus 模板把 `page.url | absolute_url` 同时当作 `page.url` 和 `page.identifier`，**域名一换，identifier 跟着变，Disqus 会把每篇文章当成新帖子，旧评论全部看不到**，而且页面不会报任何错。修法是把 identifier 固定成旧地址：

{% raw %}
```js
this.page.url = '{{ page.url | absolute_url }}';
this.page.identifier = 'https://roshameow.github.io/personal_homepage{{ page.url }}';
```
{% endraw %}

新文章也沿用这个前缀，规则保持一致。Disqus 后台的 Trusted Domains 我保持为空：**空列表表示任何域名都能加载评论**，加了新域名反而是在收紧限制。站点 shortname 里还带着旧的 github.io 字样，改不了也不影响使用。

## 6. 排查：本机 dig 结果是假的

### 6.1 Clash 的 fake-ip

配完 DNS 第一时间用 `dig` 验证，结果返回 `198.18.0.193`，一度以为记录写错了。**`198.18.0.0/15` 是 Clash fake-ip 模式分配的假地址，本机所有 DNS 查询都被它接管**，连 `dig @1.1.1.1` 也被拦截（相关的分流问题记在 [网络问题]({% post_url 2026-10-07-网络问题 %})）。绕过本地 DNS 的办法是走 DoH，直接问 Cloudflare 或 Google 的解析器：

```bash
curl -s -H 'accept: application/dns-json' \
  "https://cloudflare-dns.com/dns-query?name=blog.roshameow.com&type=CNAME"
curl -s "https://dns.google/resolve?name=roshameow.com&type=TXT"
```

DoH 返回的才是公网真实解析。新加的 TXT 记录在 Google 解析器上几秒钟就能查到，Search Console 和 GitHub 的验证都是加完记录立刻通过的。

### 6.2 验证清单

最后用一组 `curl` 把所有入口走一遍，确认跳转码和证书都对：

| 请求 | 结果 |
|---|---|
| `https://blog.roshameow.com/` | 200，证书由 GitHub 签发 |
| `https://roshameow.com/`、`http://roshameow.com/` | 302 → `https://blog.roshameow.com/` |
| `https://www.roshameow.com/docs/x?a=1` | 302，路径和参数保留 |
| `roshameow.github.io/personal_homepage/<文章>/` | 301 → 新地址对应文章 |
| `https://<服务>.roshameow.com/` | 200，Let's Encrypt 证书，90 天自动续期 |

`curl -s -o /dev/null -w "%{http_code} %{redirect_url}\n" <url>` 一行就能看状态码和跳转目标；证书到期时间用 `openssl s_client -connect <host>:443 -servername <host> | openssl x509 -noout -enddate`。**整套迁移里需要花钱的只有域名本身**，其余全部在免费额度内。
