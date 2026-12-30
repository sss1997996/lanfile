# 局域文件（LANFile）

一个自签就能装的 iOS App，解决两件事：

1. **手机看电脑**：手机直接浏览 Windows / Mac 共享文件夹里的文件，能预览、下载到手机、把手机文件传回去。电脑上不用装任何软件，靠系统自带的 SMB 共享。
2. **电脑看手机**：手机开个网页服务，电脑浏览器输入一个地址就能上传/下载手机里的文件（临时救急用，比如往电脑里扔张图片）。

## 一、编译出 ipa（不需要 Mac）

工程基于 XcodeGen，仓库里已带好 GitHub Actions 配置，用云端 macOS 机器出包。

1. 新建一个 GitHub 仓库（Private 也行）。
2. 把**本文件夹里的所有内容**（包含隐藏的 `.github` 目录）上传到仓库根目录，`project.yml` 要在根目录。
3. 推送后打开仓库的 **Actions → Build unsigned IPA**，等 5～10 分钟跑完。
4. 在这一次运行的页面底部 **Artifacts** 里下载 `LANFile-unsigned-ipa`，解压得到 `LANFile-unsigned.ipa`。

> Actions 用的是免费的 `macos-15` 机器，公有仓库免费，私有仓库每月有 2000 分钟额度，一次构建大约耗 6～10 分钟。

## 二、自签安装（Windows 上就行）

以 Sideloadly 为例：

1. 电脑装 [Sideloadly](https://sideloadly.io/) 和 iTunes（或 Apple Devices 应用，为了 USB 驱动）。
2. iPhone 用数据线连电脑，手机点「信任」。
3. Sideloadly 里选 `LANFile-unsigned.ipa`，Apple 账号填自己的 Apple ID。
4. 点 Start，输入 Apple ID 密码（用于生成开发证书），等它注入并安装完成。
5. 手机上：**设置 → 通用 → VPN 与设备管理 → 信任自己的开发者证书**。
6. 首次打开 App 会要求「本地网络」权限，必须允许，否则连不上电脑。

免费账号的两条限制要知道：

- 证书 **7 天过期**，过期后 App 打不开，重跑一次 Sideloadly 即可，文件不会丢（覆盖安装）。
- 一个免费账号同时最多 **3 个**自签 App。

## 三、Windows 上开共享（一次性设置）

1. **设置 → 网络和 Internet → 高级网络设置 → 高级共享设置**：当前网络配置文件下打开「网络发现」和「文件和打印机共享」。
2. 右键要共享的文件夹 → **属性 → 共享 → 高级共享 → 勾选「共享此文件夹」**，权限里给自己的账户「完全控制」，记下**共享名**（默认就是文件夹名，例如 `照片`、`D`）。
3. 记下电脑的 IPv4 地址：`Win + R` 输入 `cmd`，执行 `ipconfig`，看「IPv4 地址」，例如 `192.168.1.10`。
4. 确认手机和电脑连的是**同一个 Wi-Fi**，且这个 Wi-Fi 没开「AP 隔离 / 访客网络」（公司网络常见，会导致设备之间互相看不见）。

然后在 App 里：**电脑文件 → 右上角 +**，填地址、用户名、密码，点「列出电脑上的共享」，选一个就能进。

### 账号密码怎么填

- **本地账户**：用户名就是登录名，密码是开机密码。
- **微软账户登录的电脑**：用户名填**微软账号邮箱**（如 `abc@outlook.com`），密码是微软账号密码。
- 域一般留 `WORKGROUP` 即可。
- **Windows 11/10 默认禁止「访客/空密码」登录**，所以必须用有密码的账户；如果账号没设密码，先去设置里设一个。

## 四、电脑访问手机（可选功能）

App 的「电脑访问」页打开开关，会显示类似 `http://192.168.1.23:8080` 的地址，电脑浏览器输入它即可：

- 浏览手机里的文件（就是 App「本机」页那些）；
- 点「下载」把手机文件存到电脑；
- 拖拽或选文件上传到手机。

注意两点：App 必须在前台（iOS 会挂起后台进程）；端口被占用可以在设置里改。

## 五、目录结构

```
project.yml                     XcodeGen 工程定义（含 AMSMB2 依赖）
Support/Info.plist              由 XcodeGen 生成（含本地网络、文件共享权限）
.github/workflows/ios-build.yml 云端出包
LANFile/
  App/LANFileApp.swift          入口，注入 HTTP 服务与连接列表
  App/RootView.swift            四个 Tab：电脑文件 / 本机 / 电脑访问 / 设置
  Models/AppPaths.swift         沙盒路径与容量工具
  Models/FileEntry.swift        本地文件条目
  Models/FileIcon.swift         扩展名 → 图标/颜色
  Models/SMBConnection.swift    连接配置 + Keychain 存密码 + 会话
  Services/ConnectionStore.swift  已保存的电脑列表
  Services/SMBService.swift     SMB 客户端（AMSMB2 封装）
  Services/LANScanner.swift     扫同网段开着 445 端口的设备
  Services/HTTPServer.swift     手写 HTTP 服务（Network.framework）
  Services/HTTPTypes.swift      请求解析、状态码、事件
  Services/MultipartParser.swift  流式 multipart 落盘
  Services/WebPage.swift        电脑浏览器看到的页面
  Services/NetInfo.swift        本机 IP / 设备名
  Views/ComputerListView.swift  电脑列表 + 局域网扫描
  Views/AddConnectionView.swift 添加电脑、列共享
  Views/RemoteBrowserView.swift 远端浏览、下载、上传、新建/删除
  Views/FileBrowserView.swift   本机文件管理
  Views/PreviewView.swift       QuickLook 预览
  Views/TransferView.swift      电脑访问开关与记录
  Views/SettingsView.swift      端口、存储、缓存
```

## 六、常见问题

| 现象 | 原因 / 处理 |
| --- | --- |
| 提示「账号或密码不正确」 | 微软账户要填邮箱；或账户没设密码（Win 禁止空密码登录） |
| 提示「连接超时」 | 不在同一 Wi-Fi；Windows 防火墙拦了 445；路由器开了 AP 隔离 |
| 能连上但看不到共享 | 共享名写错，或共享权限里没给这个账户 |
| 扫描不到电脑 | Windows 需要开启「文件和打印机共享」，扫描只探测 445 端口 |
| App 打不开了 | 免费证书 7 天到期，重新用 Sideloadly 覆盖安装 |
| 电脑浏览器打不开地址 | App 被切到后台，回到前台重新打开开关 |
