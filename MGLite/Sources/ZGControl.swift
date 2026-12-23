import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - 实测得到的车控请求模型
//
// 全部字段来自 SSL_write 明文抓包（真实请求）：
//   POST /cvcc/controlDetail/lock
//   原文 113 字节：
//   {"clientId":"LSJEG4091TZ636559","application":{"vehLockSwitchState":2},
//    "needSendMsg":0,"timestamp":1798026841010}
//
// 注意：Swift 的 JSONEncoder 不保证 key 顺序（实测输出为
// application/needSendMsg/clientId/timestamp），而服务端对 data 做 HMAC，
// 顺序必须与原文一致。因此这里不用 Encodable，改用 OrderedJSON 手工构造。

struct LockRequest {
    var clientId: String          // 实测 = VIN
    var vehLockSwitchState: Int   // 实测：解锁 = 2
    var needSendMsg: Int          // 实测 0
    var timestamp: Int64          // 毫秒，同时用作轮询 eventId

    /// 实测：解锁 = 2；锁车值待确认（默认为 1，可覆盖）
    static func unlock(vin: String, ts: Int64) -> LockRequest {
        LockRequest(clientId: vin, vehLockSwitchState: 2, needSendMsg: 0, timestamp: ts)
    }
    static func lock(vin: String, ts: Int64) -> LockRequest {
        LockRequest(clientId: vin, vehLockSwitchState: 1, needSendMsg: 0, timestamp: ts)
    }

    /// 严格按抓包顺序输出：clientId → application{vehLockSwitchState} → needSendMsg → timestamp
    func jsonBody() -> String {
        var app = OrderedJSON()
        app.set("vehLockSwitchState", vehLockSwitchState)

        var root = OrderedJSON()
        root.set("clientId", clientId)
        root.set("application", app)
        root.set("needSendMsg", needSendMsg)
        root.set("timestamp", timestamp)
        return (try? MGClient.compactJSON(root)) ?? "{}"
    }
}

/// 轮询 GET /cvcc/controlDetail/vcResult 的路径
enum VCResult {
    static func path(vin: String, eventId: Int64) -> String {
        "/cvcc/controlDetail/vcResult?clientId=\(vin)&eventId=\(eventId)"
    }
}

// MARK: - 车控类型 → vehLockSwitchState 映射（脱壳 dex 实读）
//
// 来源：classes10 / com.zone.tsp.biz.vehicle.controller.SingleController#a(I)I
// 该方法是 sparse-switch，把业务类型编号 type 映射成下发的 vehLockSwitchState。
// 实测校验：点击「解锁」抓到的 body 为 vehLockSwitchState=2，与本表 type=2 一致。
enum ZGControlState {
    /// type -1,1,6,8,12,16,23,36,68,74,78,83,86,90 → 1
    static let group1: Set<Int> = [-1, 1, 6, 8, 12, 16, 23, 36, 68, 74, 78, 83, 86, 90]
    /// type 2,10,13,17,24,35,63,69,73,79,84,87,91 → 2
    static let group2: Set<Int> = [2, 10, 13, 17, 24, 35, 63, 69, 73, 79, 84, 87, 91]
    /// type 14,18,20,25,49,64,88 → 3
    static let group3: Set<Int> = [14, 18, 20, 25, 49, 64, 88]
    /// type 15,19,21,48,65,89 → 4
    static let group4: Set<Int> = [15, 19, 21, 48, 65, 89]

    /// 复刻 SingleController#a(I)I；未知 type 返回 0（与原始 goto_c 一致）
    static func switchState(forType type: Int) -> Int {
        if group1.contains(type) { return 1 }
        if group2.contains(type) { return 2 }
        if group3.contains(type) { return 3 }
        if group4.contains(type) { return 4 }
        return 0
    }
}
