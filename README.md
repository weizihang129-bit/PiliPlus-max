<div align="center">
    <img width="180" height="180" src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png">
</div>

<div align="center">
    <h1>PiliPlus max</h1>
</div>

<div align="center">

中文 | [English](README.en.md)

![GitHub repo size](https://img.shields.io/github/repo-size/weizihang129-bit/PiliPlus-max)
![GitHub Repo stars](https://img.shields.io/github/stars/weizihang129-bit/PiliPlus-max)
![GitHub last commit](https://img.shields.io/github/last-commit/weizihang129-bit/PiliPlus-max)
![License](https://img.shields.io/badge/license-GPL--3.0-blue)

**当前版本：`2.2.2.102-pre3`（versionCode 2026120802）** · 上游基线 `tag 2.2.1`

</div>

<div align="center">
    <p>使用 Flutter 开发的哔哩哔哩第三方客户端，基于 <a href="https://github.com/bggRGjQaUbCoE/PiliPlus">PiliPlus</a> 二次开发</p>

<img src="assets/screenshots/510shots_so.png" width="32%" alt="搜索" />
<img src="assets/screenshots/174shots_so.png" width="32%" alt="视频详情与评论" />
<img src="assets/screenshots/850shots_so.png" width="32%" alt="媒体库" />
<br/>
<img src="assets/screenshots/main_screen.png" width="96%" alt="首页 / 动态 / 媒体库" />
<br/>
    <p>界面锚定上游 2.2.1 的设计语言；本分支改动的模块见下文各节。</p>
</div>

<br/>

## 适配平台

- [x] Android（通用包：armv7 + arm64 合一，`applicationId = com.example.piliplus.max`，可与官方 PiliPlus 共存）
- [x] Windows（x64，包内可执行文件 `PiliPlus max.exe`）
- [ ] iOS（代码路径在，未出包、未验证）
- [ ] Pad（同上）
- [ ] Linux（同上）

上游五个平台都保留了代码路径；**本仓库只构建并验证前两项**，其余不承诺支持。签名使用 Android Debug，不能覆盖官方包，装前请先卸载同 `applicationId` 的旧版本。

## 这个分支做了什么

改动集中在屏蔽与过滤、动态提醒、分区推荐、AI 总结、播放窗口与界面交互；其余全部沿用上游。

### 屏蔽与过滤

- [x] 关键词规则支持「纯文本 / 正则」双通道，正则提交前先试构造 `RegExp`，写坏不会让页面崩
- [x] 屏蔽设置聚合页：原来散在 5 个分组里的 19 项开关收进一页（推荐流 8 / 评论 6 / 动态 2 / 弹幕 2 / 黑名单 1），各原分组只留一行跳转入口
- [x] 评论等级屏蔽口径：拿不到用户等级时**直接屏蔽**，宁可少看也不放行
- [x] 弹幕屏蔽改为胶囊式标签：点一下删除、长按编辑、底部通栏添加
- [x] 分区按标签过滤：热门与分区榜只返回二级分区名、没有标签，改为再查一次视频标签（`?bvid=`，aid 已失效），并发 8
- [x] 全站屏蔽：标题库与分区库里的规则可合并成一套全站规则，在推荐、热门、排行、相关推荐、每周必看、入站必刷、搜索、UP 主页投稿与动态统一拦截；优先级高于「已关注 UP 豁免」，命中时输入框标红并带「全站」角标
- [x] 搜索过滤补齐字段解析：`SearchVideoItemModel` 补读 `tag` 与分区名（`typename` / `tname` 兜底），综合与视频搜索同样按标题、分区、标签三项判断
- [x] 配置迁移：全部沿用原有存储键，升级安装后老配置不丢，首次读取自动迁移到新结构
- [x] 正则条目统一按 `/表达式/` 习惯剥壳保存与校验，旧数据读取时自动规范化；导入归档、导入设置、WebDAV 恢复后立即重建运行时过滤规则与阈值，无需重启；评论长按「加入过滤」同步写入新词库

### 动态提醒（底栏数字 / 头像红点 / 左栏红点）

- [x] 口径改为「还没刷新过的新视频条数」：服务端红点不区分视频与图文、`update_num` 恒为 0，因此改为本地记录最后看到的视频动态 ID，翻页比 ID 得出条数
- [x] 显示三档：数字 / 纯红点 / 隐藏，切换即时生效
- [x] 「只统计视频」开关切换后立即按新口径重算，不必等定时刷新或切页
- [x] 范围可限定：开启「只算关注栏 UP 与特别关注」后，只统计关注栏这一批（接口单次只给 50 位）与特别关注分组；关闭则补全所有有未读的关注 UP
- [x] 算不出来就**保持原值**，绝不回退成服务端那个更大的数字
- [x] 左栏补漏与排序：不在关注栏名单里的未读 UP 提到最前；排序用两轮稳定分区，点掉红点不会跳位
- [x] 底栏数字、头像红点、左栏红点三者同源，过滤一次同时收窄，避免「底栏有数、左栏没点」

### 分区与推荐过滤

- [x] 推荐流、热门、分区榜三处共用同一套匹配逻辑
- [x] 标签接口按 `?bvid=` 查询，不再用已失效的 aid
- [x] 不在推荐列表的取数回调里补拉：末尾无条件 `page++` 会和翻页撞出重复

### AI 总结本地兜底

- [x] 官方 `view/conclusion/get` 只覆盖约两成视频，其余走四级回退
- [x] 回退顺序：本地缓存（`aiSum:<bvid>_<cid>`）→ 官方返回里内嵌的 `model_result.subtitle` → 播放器自带字幕轨（`ai-zh`）→ 下载最小带宽音轨转写后交 OpenAI 兼容接口
- [x] 官方接口请求异常（超时/断网）时，若已开启本地兜底并填了 Key，仍继续走字幕 / 转写路径，而不是直接停在「获取失败」
- [x] 音轨逐个探测：`baseUrl` 与 `backupUrl[0]` 实测多为 404（mcdn、edge 镜像），只剩镜像对象存储返回 206；取最小带宽轨（`id=30216`，64kbps，30 分钟约 14MB）
- [x] 设置项：总开关、接口地址、API Key、摘要模型、转写模型、仅 Wi-Fi、测试连接、清缓存，**默认全部关闭**，不开与上游行为一致
- [x] 降级提示分层：无字幕且时长过长、未填 Key、在移动网络下，分别给出不同提示，失败不静默
- [x] AI 总结标签页可按需显示：默认与上游一致常驻；打开后只在点过 AI 图标或进入过该标签页后出现，状态跟随视频详情页生命周期，点图标不会重复请求

### 界面交互（下拉刷新动画）

- [x] 11 种自定义下拉刷新动画（默认圆环 + A–F / H–K / 随机），全部由 `CustomPainter` 绘制，不引入第三方依赖
- [x] 设置 → 额外设置 → 「下拉刷新动画」单选切换，选中即预览；刷新完成 420ms 平稳收尾
- [x] 光晕先以 `glowColor` 模糊铺底再画锐利本体；亮色霓虹在浅色页面与封面上加 49dp 深色玻璃圆托，看得清
- [x] 设置页预览放大到 176dp 并跟随当前主题，切换款式即重播动画

### Windows 桌面分栏

- [x] Windows 视频详情页固定使用上游桌面分栏布局：左侧播放器 + 简介/关注与操作栏（投币为自绘双币图标），右侧「相关视频 / 评论 / AI总结 / 播放列表」；点击任意视频卡片直接在窗口内进入，不再因旧的竖屏布局让视频占满整窗

### Windows 压缩包更新

- [x] 把本项目 Windows 发布 zip 拖到软件窗口任意位置（主界面、视频页、设置页等）即可自动进入更新流程：校验包完整性与版本 → 解压准备 → 退出替换 → 重启；无需先进入设置页
- [x] 拖入非 zip 仅提示不操作；损坏包、同版本或低版本包会被拒绝并提示原因，原程序与用户数据不动；替换失败时尝试恢复旧版。从 2.2.1.91 发起更新时，若新进程未确认首帧，更新器会保留备份
- [x] 更新器子进程的工作目录固定切到系统临时目录，避免备份旧安装目录时因「当前目录占用」失败；替换前重试等待最长 20 秒
- [x] 更新包内置 RSA-3072 签名清单（`update_manifest.json` + `update_manifest.sig`）：App 用内置公钥验签并逐文件复核 SHA-256 与 exe 版本，缺失/伪造签名、清单与文件不一致或旧版无签名包一律拒绝（2.2.1.82）

### 小窗播放（原生实现）

- [x] 系统级悬浮窗，不是应用内浮层；按 Home 回到桌面后仍留在原位，可拖动、贴边吸附、双指缩放宽度
- [x] 控件：左上关闭、右上回播放页续播、视频区下方一排 −15s / 播放暂停 / +15s，视频区底边有细进度条
- [x] 信息栏显示「接下来播放」与下一集标题，右侧按钮切下一集；控制层与信息栏自动隐藏，单击画面唤出
- [x] 取流**原样透传 `url` 与 `backupUrl`** 交给原生逐个探测：playurl 候选里 `os=mcdn` 的 PCDN 地址实测 404，替换 host 会 403（签名绑原 host）
- [x] 请求带 `fnval=1` 直接拿音视频合一的单文件 MP4（720P，`qn=64`），原生不必再做双流合并
- [x] 回前台统一收口：不管从哪回来都先同步关闭悬浮窗并释放原生播放器；点悬浮窗跳页续播，其它方式回 App 则原页面按小窗进度原地续播，杜绝两路同时出声
- [x] 点悬浮窗回 App 只跳一次视频页：冷启动取待跳转与前台恢复收口同时触发时去重，不会叠两层相同页面

### 主题装扮

- [x] 12 套整套皮肤（**每套同时内置浅色 / 深色两种形态**）：首页 / 动态 / 我的 三个页面与下拉刷新整套联动——首页（留白重做的顶栏插画 + 描边投影搜索胶囊 + 圆托铃铛/头像 + 主题色短条指示器 + 卡片化推荐流）、动态页（页头插画 + 规则 TabBar + 「+」圆托 + 卡片化动态 + UP 栏皮肤面）、我的页（整幅满铺的页头插画 + 头像主题色环 + 经验条 + 统计/快捷入口/收藏卡片化 + 页头操作区半透明胶囊托与文字描影）、底栏插画与 3 枚取自插画的圆形图标；设置 → 主题装扮 点选一次同时选定该皮肤的浅 / 深两态，浅色模式套用浅色形态、深色模式套用深色形态，预览与列表卡片随当前模式显示对应形态；切回「默认外观」恢复原主题色设置
- [x] 页头 / 底栏插画逐套按原图比例重裁并整幅铺满：每套皮肤 6 张头图（首页 / 动态 / 我的 + 底栏，浅深各一套），选图时逐张目检人物与构图，不再用右侧淡化或模糊补丁填边
- [x] 下拉刷新皮肤联动：皮肤激活时下拉刷新自动换成该皮肤专属母题动效（12 套各一款 Canvas 绘制母题 + 双层进度环；浅色形态=乳白玻璃圆托，深色形态=深色圆托 + 强调色环），刷新动画设置页显示皮肤接管预览；切回「默认外观」恢复原 11 种样式
- [x] 插画素材取自 Pixiv 日榜（2026-12-10 ~ 12-15）高赞作品，只做裁剪 / 缩放 / 叠色 / 取色适配，不改原作内容；每套标注 illust_id、上榜日期与名次，版权归原画师所有、仅限个人自用
- [x] **卡片封面不变**：主题只改界面外壳（含卡片圆角/底色/描边/投影，不碰封面图），首页视频卡片封面始终是视频自己的原封面；效果图中的卡片插画仅为占位示意
- [x] 浅色 / 深色双形态：每套皮肤自带浅色与深色两套色板、页头插画与底栏（浅色形态 + `_dark` 深色形态），同一套皮肤在浅色模式下套用浅色形态、深色模式下套用深色形态；「外观 → 主题模式」的浅色 / 深色 / 跟随系统随时可切，跟随系统时随系统深浅自动切换同一套皮肤的两种形态
- [x] 原版原画直出 & 底栏满铺（2.2.1.68）：雾雨魔理沙 / 上杉绘梨衣 / 时崎狂三三套（原本只有深色原画）的浅色形态直接使用原主题原画（不调色），只换成 2.2.1.68 新格式（槽位裁切 + 浅色渐变 scrim）；2B 的首页改用原版原画，动态 / 我的 / 底栏保留浅色原画；全部 12 套 × 浅 / 深底栏插画改为 1242×329 满铺（仅顶缘渐隐，下缘直达屏幕底），「首页 / 动态 / 我的」三个按钮下方不再出现渐变留白或白条
- [x] 每日轮换：每天自动换一套皮肤（12 套的浅色 / 深色形态都生效）
- [x] 美术细节：顶栏状态栏左右上角可读性安全区、顶栏底边与底栏上沿向页面底色无缝过渡、底栏图标主题强调色环、轻噪点防色带；素材缺失时优雅降级不报错
- [x] 页头 / 底栏插画在手机竖屏（底部导航）下显示；Windows 桌面宽屏走侧边栏时仅应用皮肤配色（页面底色、卡片底色、主题色）

### 修复

- [x] 动态页快速切换 UP 主时保留最后选择的列表与未读数，分页游标不前进时停止加载
- [x] Android 小窗关闭时正确传回播放进度和分集信息，启动失败时保留当前播放页
- [x] Windows 可在主屏左侧或上方的副屏恢复窗口，启动清理不再触碰相邻目录
- [x] AI 音轨探测收到有效数据后即结束，下载超过 50 MiB 时中止

- [x] 回复计数：主列表 `count` 恒偏大，改用详情页 `root.count`，显示数再减去已删除条数
- [x] 置顶归位：动态页与 UP 主页共用同一套置顶排序，两处表现一致
- [x] 空降助手：默认 `https://bsb.prts.cc`，地址末尾不能带 `/`，否则拼出 `//api`
- [x] 启动图标：Android 13+ 自适应图标固定白底，避免 Material You 取色把白底染灰
- [x] 安全加固（2.2.1.82）：代理分支不再无条件跳过 TLS 证书校验；WebView/Geetest 仅允许 http/https、关闭 file/content 访问与混合内容并开启 Safe Browsing；评论区反诈第三方请求仅发送 4 个登录 Cookie，无登录态不调用、异常回退内置检查，开启前弹确认；Android 文件提供器拒绝路径穿越与越界符号链接；深链精确域名判断并防护畸形输入；小窗探测增加代际校验防竞争

## 功能

以下为上游既有能力，本仓库未改动，仅作能力概览（完整清单见上游仓库）。

- [x] 视频播放
  - [x] 双击快进/快退、双击播放/暂停、长按 2 倍速
  - [x] 垂直调亮度/音量，水平手势快进快退，上滑全屏、下滑退出
  - [x] 画质、音质、解码格式选择，视频比例与自动全屏
  - [x] 弹幕、字幕、记忆播放、高能进度条、SponsorBlock
- [x] 番剧与直播
  - [x] 番剧列表、分集切换、跳过片头片尾、追番状态
  - [x] 直播分区、直播弹幕、SuperChat、弹幕表情
- [x] 用户相关
  - [x] 关注/粉丝/黑名单查看，关注分组创建与修改
  - [x] 个人主页、动态、投稿、收藏夹
  - [x] 观看记录、稍后再看、离线缓存
- [x] 动态与评论
  - [x] 全部/投稿/番剧分类，转发、编辑、话题、投票
  - [x] 评论楼中楼、按热度/时间排序、点踩、带图评论、举报
- [x] 搜索
  - [x] 热搜、搜索历史、默认搜索词
  - [x] 投稿、番剧、直播间、用户搜索，排序与时长筛选
- [x] 消息
  - [x] 私信发图、删除/置顶/撤回、折叠消息
  - [x] 分享视频/番剧/动态/专栏/直播至消息
- [x] 设置与其他
  - [x] 主题模式（亮色/暗色/跟随系统）、Material You、高帧率、震动反馈
  - [x] 画中画、DLNA 投屏、超分辨率、WebDAV 备份与恢复
  - [x] 多账号、游客模式、无痕模式

## 下载

**本仓库不发布 Release，也没有公开的安装包下载地址。** 上游的 Releases 属于上游项目，与本仓库无关。需要安装包时从源码自行构建：

```bash
bash tools/bump-version.sh          # 版本 +1，同步 android / pubspec / pili_release.json
bash tools/build-apk-universal.sh   # 通用 APK，约 8–10 分钟
flutter build windows --release     # Windows，先关掉正在运行的 exe
python tools/pack-win.py            # 打 zip
```

依赖自备：Flutter 3.47.9、JDK 17+、Android SDK build-tools 35+、Visual Studio C++ 工具链。

Windows 打包需自备 RSA 私钥并设置环境变量 `PILIPLUS_UPDATE_KEY`（私钥 PEM 路径），必要时用 `PILIPLUS_OPENSSL` 指定 openssl；缺少时打包脚本拒绝生成包。

`pili_release.json` 不入库，新克隆的仓库没有这个文件，跑一次 `tools/bump-version.sh` 会生成；构建必须带 `--dart-define-from-file=pili_release.json`。

## 已知限制

- AI 总结的「音轨直传第三方转写服务」只在部分供应商实测通过，失败时给降级提示，不会静默失败
- 动态红点被点开后下拉刷新会重新亮起——服务端没有已读接口
- 小窗的贴边吸附在部分定制 ROM 上受系统悬浮窗权限限制
- 除 Android、Windows 外，本仓库没有其他平台的构建产物

<br/>

## 声明

本项目为个人开发的第三方开源客户端，仅用于学习、研究与技术交流，**与哔哩哔哩官方无关**；所用接口来自第三方平台公开接口，不提供、不分发任何音视频内容，不提供破解或绕过付费/会员限制的功能，请支持正版并使用官方客户端。

使用本项目可能存在账号风险，请遵守中华人民共和国法律法规及平台规则，不得用于商业或违法用途。完整条款（非官方声明、知识产权、开源合规、个人信息保护、AI 生成内容标识、未成年人保护、侵权通知、责任限制与法律适用）请务必阅读：**[完整免责声明 DISCLAIMER.md](DISCLAIMER.md)**（[英文参考版](DISCLAIMER.en.md)，如有歧义以中文版为准）。

上游与本仓库均为 **GPL-3.0**：根目录 `LICENSE` 来自上游未改动，二次分发请保持开源并保留上游版权声明；界面与交互设计的著作权归上游作者，本分支新增代码同样以 GPL-3.0 发布。

在此致敬原作者：[guozhigq/pilipala](https://github.com/guozhigq/pilipala)
在此致敬上游作者：[orz12/PiliPalaX](https://github.com/orz12/PiliPalaX) 与 [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)

感谢使用

<br/>

## 致谢

- [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
- [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)
- [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)
- [media-kit](https://github.com/media-kit/media-kit)
- [dio](https://pub.dev/packages/dio)
- 等等

<br/>
<br/>
<br/>

## Star History

<a href="https://star-history.dera.page/#weizihang129-bit/PiliPlus-max&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://star-history.dera.page/svg?repos=weizihang129-bit/PiliPlus-max&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://star-history.dera.page/svg?repos=weizihang129-bit/PiliPlus-max&type=Date" />
   <img alt="Star History Chart" src="https://star-history.dera.page/svg?repos=weizihang129-bit/PiliPlus-max&type=Date" />
 </picture>
</a>
