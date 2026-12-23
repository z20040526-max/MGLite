# MG Lite — iOS 车控客户端

从 Android **MG Live 2.3.1**（`com.saicmotor.mg`）还原协议接口，重写的一款极简 iOS 车控 App。

---

## 1. 逆向结果（已在真机验证的部分）

### 1.1 安装包与加固

| 项 | 值 |
|---|---|
| 包名 | `com.saicmotor.mg` |
| 版本 | 2.3.1 (versionCode 153) |
| APK 大小 | 218,811,479 字节 |
| APK MD5 | `03dffb8e8e35dbc1df976888ecce31bf` |
| 加固 | 腾讯乐固（`com.security.shell.V5App` + `libsgmain.so` + `libNetHTProtect.so`） |

原始 APK 保持在 `/sdcard/Download/mglive_base.apk`，未做任何修改。

### 1.2 脱壳方法

- 加固 dex 在运行时解密进 `base.vdex` 映射区（`/proc/<pid>/maps` 中为 90 MB 可写段）。
- 从 `/proc/<pid>/mem` 按字节偏移 dump 该段 → 得到 `vdex027` 容器。
- 扫描容器内 dex 魔数，抽出 **21 个 dex**，逐个校验 Adler32 校验和 + SHA1 签名。
- 结果：**21/21 通过，0 失败**。

### 1.3 网关与签名

| 项 | 值 |
|---|---|
| API Host | `https://capi-pv.saicmotor.com` |
| 路径前缀 | `/app-mp` |
| 签名算法 | `HmacSHA256` |
| 签名密钥（MG） | `93721c4cc37640a29a1abf4e` |
| app-type | `mgapp` |
| brandCode / appId | `2` / `MG` |

**签名方式**（`SignUtils.sign`）：

```
msg = sort([data, path, timestamp, appType]).join("")
sign = Base64( HmacSHA256(msg, privateKey) )   // 无换行，trim
```

- `path` 是**不含 `/app-mp` 前缀**的相对路径，如 `vp/1.1/requestLock`
- `data` 是**紧凑无空格 JSON 字符串**（Gson 序列化结果）
- `timestamp` 为毫秒字符串
- 服务端会重新计算并校验，任何一项不同都会失败

**请求头**：

```
timestamp: <ms>
app-type: mgapp
sign: <上面算出的 Base64>
brandCode: 2
appId: MG
token: <登录后获得>
Content-Type: application/json;charset=UTF-8
```

**请求体**：

```json
{"data":"{\"业务字段\":...,\"nonce\":\"93721c4cc37640a29a1abf4e<UUID>\"}"}
```

`nonce = privateKey + UUID.randomUUID()`。

### 1.4 协议验证证据

对 `thirdToken/1.0/thirdLogin` 用**同一请求**只更换签名密钥：

| 签名 | 服务器响应 |
|---|---|
| 正确密钥 | `14101 账号已失效，请重新登录`（验签通过，进入业务层） |
| 错误密钥（24 个 0） | `14102 令牌为空`（验签失败，被拦截） |

响应随密钥变化，**确证签名算法与参数拼装完全正确**。

> 说明：早期曾用 `user/2.0/findBoundVehicleList` 做 200 判断，该接口先鉴权后验签，因此那次对照无效，已作废。最终结论以 `thirdLogin` 对照为准。

### 1.5 接口清单（已提取，共 200+ 条）

**登录/鉴权**
- `thirdToken/1.0/thirdLogin`、`thirdToken/1.0/refreshToken`
- `uais/1.0/quickLoginByVcodeV2`、`uais/1.1/graphicVerificationV2`
- `user/1.0/verifyCode2MobileWithVinV2`、`user/1.0/validateVCode`
- `user/1.0/logoutV2`、`user/1.0/registDeviceIdV2`

**车辆**
- `user/2.0/findBoundVehicleList` — 已绑定车辆列表
- `user/2.0/findBoundVehicleInfo`、`user/4.5/findBoundVinList`
- `user/1.0/findByVin`、`user/2.0/findVehicleInfo`
- `vehicle/6.0/getFuncByVin` — 该车支持的功能

**车控（`/vp`）**
- `vp/1.1/requestLock` / `requestUnlockVehicle`
- `vp/1.1/requestTurnOnAc` / `requestTurnOffAc`
- `vp/1.1/requestFindVehicle`
- `vp/1.1/requestUnlockBoot` / `requestUnlockHood`
- `vp/1.1/requestOpenWindow` / `requestCloseWindow`
- `vp/1.0/requestTurnOnAcHeating` / `requestTurnOnAcRefrigeration`
- `vp/1.0/requestHeatedSeat` / `requestStopHeatedSeat`
- `vp/1.0/requestTurnOnAirClean` / `requestTurnOffAirClean`
- `vp/1.2/getVehicleStatus` / `vp/1.0/getControlStatus`

**充电**
- `charge/1.0/chargeControl`、`charge/1.0/chargeSetting`
- `charge/1.0/reserveChargeSetting`、`charge/1.0/heatBatteryPack`
- `charge/1.0/getCommandStatus`

**车控请求体**（`VehicleCommandRequest`）：

```json
{"vin":"...","auth_type":"0","control_time":<秒级时间戳>}
```

---

## 2. iOS 应用

### 2.1 目录

```
MGLite.xcodeproj/
MGLite/
  Sources/
    MGLiteApp.swift      入口
    HomeView.swift       主界面
    CarStore.swift       状态管理
    MGClient.swift       网络层（签名+请求+解析）
    MGSign.swift         签名（等效复刻 SignUtils）
    MGConfig.swift       品牌配置
    MGModels.swift       车辆/状态/指令模型
    MGService.swift      真实接口 + Demo 实现
    OrderedJSON.swift    保序 JSON（对齐 Gson 字段顺序）
    SelfTest.swift       签名自检（6 组参照值）
  Resources/Info.plist
```

### 2.2 界面设计取舍

针对「复杂、丑」的两点问题：

- **一屏看完**：车名/车牌 → 三枚状态胶囊（电量、续航、锁止）→ 两列大按钮
- **只留高频**：锁车、解锁、开空调、关空调、寻车、开后备箱，共 6 个
- **去掉的**：商城、资讯、活动、积分、社区、多级卡片、启动广告
- **深色单一主题**：`#0B0E14 → #111827` 渐变，按钮按压有缩放反馈
- 下拉刷新；指令下发后自动回读状态

### 2.3 签名自检

`SelfTest.run()` 内置 6 组参照值：涉及中文（`上海外滩`）、UUID 长串、`==` 填充、极短输入，与 Java/Python 实现输出逐字节一致。

在 Xcode 中 Debug 启动调用即可确认：

```swift
SelfTest.run()
```

---

## 3. 构建与签名安装

### 3.1 需要你先做的

1. 用 **Xcode 15+** 打开 `MGLite.xcodeproj`
2. 选中 **MGLite** target → Signing & Capabilities
3. **Bundle Identifier** 改成你自己的唯一值（默认 `com.yourname.mglite`）
4. **Team** 选你的 Apple ID（免费账号即可，7 天有效期；付费开发者 1 年）
5. 连接 iPhone，选择设备，**Run**

### 3.2 证书签名安装（不走 Xcode）

三种方式任选：

| 方式 | 前提 | 说明 |
|---|---|---|
| **Sideloadly** | Windows/Mac + Apple ID | 拖入 `.ipa`，输入 Apple ID，自动签 7 天 |
| **AltStore** | 电脑装 AltServer | 首次经 AltServer 安装，之后设备端可续签 |
| **TrollStore** | 设备支持（iOS 14.0–16.6.1 等） | 无需签名，永久有效 |

导出 `.ipa`：Xcode → Product → Archive → Distribute App → **Custom** → 选 **Copy App** 得到 `.app`，压缩成 zip 后改名 `.ipa` 即可（`Payload/MGLite.app` 结构）。

### 3.3 接入真实车辆

App 默认跑 **演示模式**（假数据，用于看界面）。

点右上角钥匙图标 → 粘贴 token → 连接。token 存本机钥匙串。

---

## 4. 待补事项（诚实标注）

| 项 | 状态 |
|---|---|
| 签名算法、网关、密钥、接口清单 | ✅ 已完成并验证 |
| Swift 签名实现 | ✅ 与 Java 输出逐字节一致（离线比对） |
| Xcode 工程结构 | ✅ 引用完整性已校验 |
| **Swift 代码实际编译** | ⚠️ **未验证**——本机无 Apple SDK/SwiftUI，需你在 Xcode 编译 |
| **真机车控指令** | ⚠️ **未验证**——缺 token 与 VIN |
| 响应字段名 | ⚠️ 模型用宽松解析（多候选 key），首次接真实数据可能需要按实际 JSON 微调 |

响应字段（`getVehicleStatus`）目前用多候选 key 兜底解码，拿到真实返回后可精确收敛。

---

## 5. 安全边界

- 只读取了你自己设备上、你自己安装的 App，以及你本人账号的数据
- 原始 APK 未改动，MD5 与安装时一致
- 未修改 MG Live 的任何文件与数据
- 未向任何第三方发送你的账号信息
- token 仅保存在 iOS 本机钥匙串
---

# 附：真实车控协议（实测还原，2026-12-23）

## 一、真实网关（与原 smali 推断不同）

早期我从 smali 静态分析得出 `capi-pv.saicmotor.com` + `/vp/1.1/requestLock`，
经真机抓包证明**对你这台车不适用**，已作废。实际走：

| 项 | 实测值 |
|---|---|
| Host | `https://app-vc.z-onesoft.com` |
| VIN | `LSJEG4091TZ636559` |
| 车型 / 车牌 | MG 07 / 豫EDC1945 |
| appKey | `a253c4c1a5e54a21826d1a6fa87b21b8` |
| 鉴权 | `x-token: Bearer <JWT>` |

## 二、签名方程（`SignUtil.getAuthorization`，已在脱壳 dex 中完整读出）

```
msg  = nonce + "\n" + timestamp + "\n" + method + "\n" + path + "\n" + appKey
x-sign = Base64( HmacSHA256(msg, appSecret), NO_WRAP )    // 44 字符
nonce  = timestamp + 20 位随机小写字母数字（共 33 字符）
```

实测校验：`x-timestamp` 与 `x-nonce` 前 13 位**完全相等**，nonce 长度 33，
`x-sign` 长度 44，全部吻合。

**未取得**：`appSecret`。它是 `SecurityGuardManager.getAppSecret(II)` 这个
`private final native` 方法返回的，实现在 `libsecurityGuard.so`
（SHA-256 `0b7a998231cb94950ac16586d68c2a6f8254d24599a38730f3d71c64d7360695`，
JNI 符号 `Java_com_zone_tsp_security_SecurityGuardManager_getAppSecret`）。
用 18 个 Java 常量候选对 154 个真实样本反推，全部不匹配 —— 密钥确实只在原生层。

## 三、解锁/锁车请求（实测，字节级核对通过）

```
POST /cvcc/controlDetail/lock
Content-Type: application/json; charset=UTF-8
Content-Length: 113
```

请求体（**长度 113，与抓包 Content-Length 完全一致**）：

```json
{"clientId":"LSJEG4091TZ636559","application":{"vehLockSwitchState":2},"needSendMsg":0,"timestamp":1798026841010}
```

- `vehLockSwitchState = 2` → 解锁（实测）
- `vehLockSwitchState = 1` → 锁车（**推断**，需再抓一次确认）
- `needSendMsg = 0` → 不发短信
- `timestamp` 毫秒，同时作为结果轮询的 `eventId`

结果轮询：

```
GET /cvcc/controlDetail/vcResult?clientId=<VIN>&eventId=<同一个 timestamp>
```

字段顺序必须与原文一致（`MGClient.compactJSON` 签名用的是同一个 data 串，
顺序错则服务端拒签）。Swift 的 `JSONEncoder` 不保序，实测输出为
`application/needSendMsg/clientId/timestamp`，**已改用 OrderedJSON 手工构造**。

## 四、已抓到的真实接口清单（部分）

```
POST /cvcc/controlDetail/lock             ← 车控下发
GET  /cvcc/controlDetail/vcResult         ← 车控结果轮询
POST /cvcc/controSetting/getRemoteControlTimeList
POST /car/api/app/currentVehicle          ← 当前车辆
POST /csm/sentryMode/acquireSentryModeStatus  ← 哨兵
POST /csm/rtc/acquireCalledList
POST /biz/cvl/digitalMapping/queryMappingData
GET  /app/config/api/powerKeepOn/getStatus?vin=
GET  /car/mileage/getByVin?vin=
GET  /car/ota/upgrade_task_query?vin=
GET  /app/cid/secureChannel/getCarActivationStatus?vin=
POST /cca/api/getFullPrivilege
POST /cca/api/dupPlatformGrant/getPrivilege
GET  /cmc/message/phone/unReadCount?msgCat=10
```

抓到请求总数：**154+ 条**（SSL_write 明文 hook）。

## 五、这套协议的安全前提

- `x-sign` 依赖 `appSecret`，该值在原生库，未取得
- token 为 JWT，`exp = 1798629377`，过期需重新登录换新 token
- 未取得 `appSecret` 时，iOS 端**无法自行签名**，调用会被服务端拒绝

---

# 六、appSecret 已取得并验证（关键突破）

## 6.1 密钥值

```
appSecret = 6a09bb55e9fe48a5a4c373c58b2f5f2b
```

## 6.2 怎么找到的

1. REA 字符串扫描 `libsecurityGuard.so`（SHA-256 `0b7a9982…0695`）→ 230 条字符串，
   **其中没有明文密钥**（只有 JNI 符号名与 C++ 符号）。
2. 用 `re` 扫 so 内的 32 位十六进制串 → 得到 **16 个候选**。
3. 拿这 16 个值逐个对**真实抓包的 x-sign** 做 HMAC 试算 → 命中 1 个。

## 6.3 验证（3/3 全部命中，跨三种不同接口）

| # | 方法 | 路径 | 结果 |
|---|---|---|---|
| 1 | POST | `/cvcc/controlDetail/lock` | ✅ 签名完全一致 |
| 2 | POST | `/biz/cvl/digitalMapping/queryMappingData` | ✅ 签名完全一致 |
| 3 | GET | `/cvcc/controlDetail/vcResult` | ✅ 签名完全一致 |

样本 1 的复现结果：

```
计算值 = Xaw4kfNFjILXI7/8sVxysMncNe13Ra7LjeYav8JJEjM=
抓包值 = Xaw4kfNFjILXI7/8sVxysMncNe13Ra7LjeYav8JJEjM=
一致   = True
```

**Swift 实现同样 3/3 通过**（`Swift 对真实抓包: 3/3`），即 iOS 端算出的签名
就是服务器认可的那个。

## 6.4 完整车控调用链（可直接用）

```
1) POST https://app-vc.z-onesoft.com/cvcc/controlDetail/lock
   Header: t-brand/t-channel/t-tenantcode/t-username/sdk-version-*/x-v
           t-usertype/t-osversion/t-deviceversion/t-devicetype/t-devicescreen
           t-platform/t-deviceid/vin/path
           x-timestamp/x-nonce/x-sign/x-appkey/x-token
   Body:   {"clientId":"<VIN>","application":{"vehLockSwitchState":2},
            "needSendMsg":0,"timestamp":<ms>}          // 113 字节
2) GET  /cvcc/controlDetail/vcResult?clientId=<VIN>&eventId=<同一个 timestamp>
```

- `vehLockSwitchState = 2` → 解锁（实测）
- `vehLockSwitchState = 1` → 锁车（推断，未实测）
- `eventId` 就是下发请求里的 `timestamp`

## 6.5 代码位置

| 文件 | 作用 |
|---|---|
| `ZGConfig.swift` | 网关/密钥/各类固定头值（含已验证 appSecret） |
| `ZGSign.swift`（在 ZGConfig 内） | 五段换行 HMAC 签名 |
| `ZGControl.swift` | 锁车/解锁请求体（保序，113 字节核对通过） |
| `ZGService.swift` | 完整请求构造 + 车控 + 轮询 + 车辆信息 |

## 6.6 仍然存在的风险与前提

- `token` 是 JWT，`exp = 1798629377`，过期后必须重新登录换新。
- `t-deviceid` 实测绑定设备，换设备可能需重新绑定。
- **锁车值 `1` 是推断**，只实测到解锁 `2`；上线前应再抓一次锁车确认。
- 未实测任何"下发成功"的完整响应体，`vcResult` 的返回字段仍未知。

---

# 七、车控类型映射表（脱壳 dex 实读，40 个 type）

来源：`classes10` / `com.zone.tsp.biz.vehicle.controller.SingleController#a(I)I`
（sparse-switch），把业务 type 映射成下发的 `vehLockSwitchState`：

| vehLockSwitchState | type 列表 | 数量 |
|---|---|---|
| 1 | -1, 1, 6, 8, 12, 16, 23, 36, 68, 74, 78, 83, 86, 90 | 14 |
| 2 | 2, 10, 13, 17, 24, 35, 63, 69, 73, 79, 84, 87, 91 | 13 |
| 3 | 14, 18, 20, 25, 49, 64, 88 | 7 |
| 4 | 15, 19, 21, 48, 65, 89 | 6 |
| 0 | 其他（原文 goto_c 默认） | — |

**交叉验证**：实测点击「解锁」下发的 body 为 `vehLockSwitchState:2`，
对应 type=2，与该表一致。

Swift 实现见 `ZGControl.swift` 的 `ZGControlState`。

## Token 时效

真实 token 为 JWT，实测 payload：

```
userId      = 1342688
deviceId    = 2adf21d4a2533d818077b71c7c98f305
tenantCode  = R_Tenant
brand       = MG
iat         = 1798024573  (2026-12-23 19:16:13)
exp         = 1798629373  (2026-12-30 19:16:13)  → 有效期 7 天
```

过期后需在手机端重新登录换取新 token；签名逻辑不受影响。
`ZGToken.state(of:)` 提供剩余有效期判断，供界面提示。

---

# 八、真实响应体（来自 App 自身网络日志，已解析验证）

## 8.1 vcResult（车控执行结果）

实测原文（App `httpResponseData` 日志，非推断）：

```
{channelId=3.0, clientId=LSJEG4091TZ636559, eventId=1.79802681374E12,
 status={
   sim={state=0.0, message=正常, extendMessage=无, errorCode=null},
   isOnline={state=1.0, message=唤醒中, extendMessage=无, errorCode=null},
   constraint={state=0.0, message=正常, extendMessage=无, errorCode=null},
   controlResult={state=-1.0, message=准备执行, extendMessage=无, errorCode=0.0}
 }}
```

**关键点：这不是 JSON**，是 Java `toString` 风格（`key=value`，`{}` 嵌套，`,` 分隔）。
所以 `ZGResponse.swift` 用 `JavaObjParser` 字符串解析，而不是 `JSONDecoder`。

字段语义（由实测值 + state 数值推断）：

| 字段 | 实测 | 含义 |
|---|---|---|
| `sim.state` | 0.0 | 正常 |
| `isOnline.state` | 1.0 | 唤醒中（需先唤醒再执行） |
| `constraint.state` | 0.0 | 无限制 |
| `controlResult.state` | **-1.0** | 准备执行 |
| `controlResult.state` | 0 | 执行完成（推断） |

**验证**：Swift 解析器对上述原文跑出 8/8 字段正确（channelId/clientId/eventId/isOnline/
controlResult.state/message/isOnline.message/isFinished）。

## 8.2 其它已抓到的真实响应

| 接口 | 响应 |
|---|---|
| `/csm/sentryMode/acquireSentryModeStatus` | `{status=2.0, activeStatus=2.0, socThresholdSetSts=null}` |
| `/csm/rtc/acquireCalledList` | `{calledList=[]}` |
| `/app/config/api/powerKeepOn/getStatus` | `{isRunning=false, isPetModeRunning=false}` |

共解析出 **78 条**接口→响应映射（来自 `lf.log` / `ssl.log` 的 `httpResponseData`）。

## 8.3 仍缺

- 车控**成功完成**时的 `controlResult.state` 终值（目前只观测到 -1.0 准备执行）
- `getVehicleStatus` 类含电量/续航的响应体（z-onesoft 侧未抓到该接口明文）
- `mp.ebanma.com` 那套签名（独立系统，未破解；但车控不依赖它）
