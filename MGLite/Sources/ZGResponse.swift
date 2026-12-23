import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - vcResult 真实响应模型
//
// 全部字段来自 App 自身网络日志（httpResponseData 明文），非推断：
//
// {channelId=3.0, clientId=LSJEG4091TZ636559, eventId=1.79802681374E12,
//  status={ sim={state=0.0, message=正常, extendMessage=无, errorCode=null},
//           isOnline={state=1.0, message=唤醒中, extendMessage=无, errorCode=null},
//           constraint={state=0.0, message=正常, extendMessage=无, errorCode=null},
//           controlResult={state=-1.0, message=准备执行, extendMessage=无, errorCode=0.0} }}
//
// 注意：服务端返回的是 Java 的 toString 风格（key=value，用 {} 与 , 分隔），
// 不是标准 JSON。因此这里按字符串解析，而不是 JSONDecoder。

struct VCResultModel {
    var channelId: Double?
    var clientId: String?
    var eventId: Double?
    var status: Status?
    /// 原始文本，便于上层展示与排错
    var raw: String = ""

    struct Status {
        var sim: Item?
        var isOnline: Item?
        var constraint: Item?
        var controlResult: Item?
    }

    struct Item {
        var state: Double?
        var message: String?
        var extendMessage: String?
        var errorCode: String?
    }

    /// 指令是否已执行完成（state == 0 表示正常结束；-1 为准备执行；1 为进行中）
    var isFinished: Bool {
        (status?.controlResult?.state ?? -1) == 0
    }
    /// 车辆是否在线可执行
    var isOnline: Bool {
        (status?.isOnline?.state ?? 0) == 1
    }
    var summary: String {
        status?.controlResult?.message ?? "未知"
    }
}

/// 解析 Java toString 风格的对象串（key=value, 嵌套 {}）
enum JavaObjParser {
    /// 从整串里取某个顶层 key 的原始子串（含 {}）
    static func subObject(_ key: String, in s: String) -> String? {
        guard let r = s.range(of: key + "=", options: []) else { return nil }
        let rest = String(s[r.upperBound...])
        if rest.hasPrefix("{") {
            var depth = 0
            for (i, ch) in rest.enumerated() {
                if ch == "{" { depth += 1 }
                if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        return String(rest.prefix(i + 1))
                    }
                }
            }
        }
        return nil
    }

    /// 取标量值：key=value（到下一个逗号或右括号为止）
    static func scalar(_ key: String, in s: String) -> String? {
        guard let r = s.range(of: key + "=") else { return nil }
        let rest = s[r.upperBound...]
        var out = ""
        for ch in rest {
            if ch == "," || ch == "}" { break }
            out.append(ch)
        }
        let v = out.trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? nil : v
    }

    static func parseVCResult(_ text: String) -> VCResultModel {
        var m = VCResultModel()
        m.raw = text
        let body = text.hasPrefix("{") ? text : "{\(text)"
        m.channelId = scalar("channelId", in: body).flatMap(Double.init)
        m.clientId  = scalar("clientId", in: body)
        m.eventId   = scalar("eventId", in: body).flatMap(Double.init)

        if let st = subObject("status", in: body) {
            func item(_ k: String) -> VCResultModel.Item? {
                guard let sub = subObject(k, in: st) else { return nil }
                return .init(state: scalar("state", in: sub).flatMap(Double.init),
                             message: scalar("message", in: sub),
                             extendMessage: scalar("extendMessage", in: sub),
                             errorCode: scalar("errorCode", in: sub))
            }
            m.status = .init(sim: item("sim"), isOnline: item("isOnline"),
                             constraint: item("constraint"),
                             controlResult: item("controlResult"))
        }
        return m
    }
}

// MARK: - 其它真实响应

struct SentryStatus: Decodable {
    var status: Double?
    var activeStatus: Double?
    var socThresholdSetSts: Double?

    enum CodingKeys: String, CodingKey {
        case status, activeStatus, socThresholdSetSts
    }
}

struct PowerKeepOnStatus {
    var isRunning: Bool
    var isPetModeRunning: Bool

    static func parse(_ text: String) -> PowerKeepOnStatus {
        let run = text.contains("isRunning=true")
        let pet = text.contains("isPetModeRunning=true")
        return .init(isRunning: run, isPetModeRunning: pet)
    }
}