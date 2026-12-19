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
last_modified_at: 2026-12-20T01:17
created: 2026-12-20T00:13
---
博客从 `roshameow.github.io/personal_homepage` 迁到 `blog.roshameow.com`，涉及四部分：

1. **域名**：注册商、价格、名字是否可注册；
2. **子域名与跳转**：博客、主站、自建服务各用哪个地址，主站暂时跳转到博客；
3. **HTTPS**：GitHub Pages 的证书，以及云服务器上自建服务的证书；
4. **旧网址上的状态**：GitHub 旧链接、Search Console 收录、Disqus 评论线程。

费用只有域名本身，`.com` 每年 11.17 美元。博客构建链的升级见 [Jekyll 博客升级]({% post_url 2026-12-19-blog-upgrade %})。

---

## 1. 地址与 DNS 记录

```text
roshameow.com / www  ──AAAA 100::（Proxied）──> Cloudflare Redirect Rule ──302──> blog.roshameow.com
blog.roshameow.com   ──CNAME（DNS only）──────> <用户名>.github.io ──> GitHub Pages（personal_homepage 仓库）
<服务>.roshameow.com ──A（DNS only）──────────> 云服务器 nginx :80/:443 ──SSH 反向隧道──> Mac mini 127.0.0.1
roshameow.github.io/personal_homepage/*  ──GitHub 自动 301──> blog.roshameow.com/*
```

| 名称 | 类型 | 内容 | 代理 | 用途 |
| :--- | :--- | :--- | :--- | :--- |
| `blog` | CNAME | `<用户名>.github.io` | DNS only | 博客 |
| `@`、`www` | AAAA | `100::` | Proxied | 跳转占位，请求在 Cloudflare 边缘被规则处理 |
| `<服务>` | A | 云服务器公网 IP | DNS only | 自建服务 |
| `@` | TXT | `google-site-verification=...` | — | Search Console 网域验证 |
| `_github-pages-challenge-<用户名>` | TXT | GitHub 生成的验证码 | — | GitHub Pages 域名验证 |

主站跳转规则（Rules → Redirect Rules）：

```
条件：(http.host in {"roshameow.com" "www.roshameow.com"})
目标：concat("https://blog.roshameow.com", http.request.uri.path)
状态码：302，保留 query string
```

以后上线主站：删除这条规则，把 `@`、`www` 的 `100::` 换成实际记录。

---

## 2. 配置与踩坑全景

| 项目 | 需求 / 现象 | 原因 | 处理 |
| :--- | :--- | :--- | :--- |
| **注册商** | 选 `.com` 注册商 | 首年价接近，差别在续费价：<br>• Cloudflare 11.17 美元 / 续费 11.17 美元（成本价，DNS 须托管在 Cloudflare）<br>• Porkbun 11.81 美元 / 11.81 美元<br>• Namecheap 首年有促销 / 续费 16–20 美元 | **Cloudflare Registrar**：<br>• 开自动续费，WHOIS 隐私默认开启；<br>• 免费套餐 DNS 不限域名、子域名和查询次数；<br>• `.io`、`.ai` 续费 50–80 美元 起，未选。 |
| **域名名字** | 不用真名，确认是否已被注册 | 域名会出现在所有子域名、WHOIS 和证书透明度日志中。 | **用 GitHub ID，查注册局 RDAP**：<br>• `.com`：`https://rdap.verisign.com/com/v1/domain/<名字>.com`，404 未注册，200 已注册；<br>• 其他后缀：`https://rdap.org/domain/<名字>.<后缀>`；`.me`、`.io`、`.cc` 等国家后缀的 RDAP 不完整，以注册商搜索结果为准。 |
| **博客地址** | 以后要做单独的个人主站 | 博客放在根域名，上线主站时文章网址要再迁一次。 | 博客放 `blog.`，根域名留给主站；GitHub Pages 一个仓库只能绑一个自定义域名、不支持通配符，以后的静态项目各用一个子域名。 |
| **主站跳转** | 根域名暂时没有服务器 | Cloudflare 跳转规则只对 Proxied 记录生效。 | `@`、`www` 加 `AAAA 100::`（IPv6 丢弃地址）并开代理；用 302 而非 301，避免浏览器长期缓存跳转。 |
| **GitHub Pages 绑定** | CSS、站内链接多一层路径 | 原为项目站点，`baseurl: "/personal_homepage"`。 | **三处一起改**：<br>• 仓库根目录 `CNAME` 文件：`blog.roshameow.com`；<br>• Settings → Pages → Custom domain；<br>• `_config.yml`：`url: "https://blog.roshameow.com"`，`baseurl: ""`。 |
| **Pages 证书** | Enforce HTTPS 不可用；设置页显示 "DNS Check in Progress" | 证书由 GitHub 向 Let's Encrypt 申请，要求 DNS 直接解析到 GitHub。 | `blog` 记录保持 DNS only；证书签发后开 Enforce HTTPS。"DNS Check in Progress" 无需操作，检查完成后自动更新。 |
| **旧链接** | 外链与收录指向 github.io 地址 | — | 绑定后 GitHub 自动 301：`roshameow.github.io/personal_homepage/<文章>/` → `blog.roshameow.com/<文章>/`，路径一一对应。 |
| **子域名接管** | 子域名 CNAME 仍在、仓库已删除时，他人可绑定同名域名 | 未验证的域名任何账号都能在 Pages 中绑定。 | 账号 Settings → Pages → Verified domains 添加 `roshameow.com`，按提示加 `_github-pages-challenge-<用户名>` TXT。 |
| **自建服务入口** | Mac mini 上只监听 `127.0.0.1` 的 Web 服务 | 已有链路：`ssh -N -R` 反向隧道到云服务器，nginx 为 `default_server`，接受任意域名。 | 只加一条 A 记录指向云服务器，链路不改。 |
| **自建服务 HTTPS** | 开 Cloudflare 代理即可获得证书，但 nginx 按 IP 限流（API 每秒 2 次） | 开代理后 `$remote_addr` 均为 Cloudflare 出口 IP，所有访问者共用少数几个 IP 的限流额度。 | **保持 DNS only，服务器自签 Let's Encrypt**；如需开代理，需同时配置 `set_real_ip_from` 加 Cloudflare IP 段。 |
| **certbot webroot 验证失败** | `/.well-known/acme-challenge/` 返回 404 | nginx 原有规则 <code>location ~ (^&#124;/)\. { return 404; }</code> 拦截所有以点开头的路径。 | **加前缀匹配**（`^~` 命中后不再检查正则，其余点文件仍为 404）：<br>`location ^~ /.well-known/acme-challenge/ { root /var/www/letsencrypt; }`<br>• 原 server 块加 `listen 443 ssl` 与证书路径，HTTP/HTTPS 共用路由和限流；<br>• 续期用 certbot 自带 systemd timer，`--deploy-hook "systemctl reload nginx"`，`certbot renew --dry-run` 通过；<br>• 云防火墙开 443，作用范围限定为该实例的网络标签；HTTP 不强制跳转。 |
| **Search Console** | 新域名需要重新验证 | 网址前缀资源只覆盖单个地址。 | **网域资源 `roshameow.com`**，覆盖全部子域名：<br>• 验证选"任何 DNS 提供商"，手动加 TXT；不使用"授权 Google 访问 Cloudflare"，避免 Google 长期持有 DNS 修改权限；<br>• 提交 `https://blog.roshameow.com/sitemap.xml`（jekyll-sitemap 生成）。 |
| **Disqus 评论** | 换域名后旧文章评论不显示，页面无报错 | 模板把 <code>page.url &#124; absolute_url</code> 同时作为 `page.url` 和 `page.identifier`，域名变化后 identifier 变化，Disqus 视为新帖子。 | identifier 固定为旧地址前缀，见下方代码；新文章沿用同一前缀。 |
| **Disqus Trusted Domains** | 是否需要添加新域名 | 列表为空时允许任何域名加载评论；添加后只允许列表内的域名。 | 保持为空。后台 General 中的站点名与 Website URL 改为新地址。 |
| **本机 `dig` 结果** | 新记录查出 `198.18.0.193` | Clash Fake-IP 接管本机 DNS，`dig @1.1.1.1` 同样被拦截。 | 用 DoH 查询，见 [网络问题]({% post_url 2026-10-07-网络问题 %}) 第四节第 15 项。 |

Disqus identifier（`_includes/disqus-comments.html`）：

{% raw %}
```js
this.page.url = '{{ page.url | absolute_url }}';
this.page.identifier = 'https://roshameow.github.io/personal_homepage{{ page.url }}';
```
{% endraw %}

---

## 3. 验证

| 请求 | 结果 |
| :--- | :--- |
| `https://blog.roshameow.com/` | 200，GitHub 签发的证书 |
| `https://roshameow.com/`、`http://roshameow.com/` | 302 → `https://blog.roshameow.com/` |
| `https://www.roshameow.com/docs/x?a=1` | 302 → `https://blog.roshameow.com/docs/x?a=1` |
| `roshameow.github.io/personal_homepage/<文章>/` | 301 → `blog.roshameow.com/<文章>/` |
| `https://<服务>.roshameow.com/` | 200，Let's Encrypt 证书，90 天自动续期 |
| DoH 查询 TXT | Google 解析器数秒内返回新记录；Search Console 与 GitHub 验证均一次通过 |

```bash
curl -s -o /dev/null -w "%{http_code} %{redirect_url}\n" <url>
echo | openssl s_client -connect <host>:443 -servername <host> 2>/dev/null | openssl x509 -noout -enddate
gh api repos/<用户名>/<仓库>/pages
```
