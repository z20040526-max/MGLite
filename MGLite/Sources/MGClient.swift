import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking   // Linux 上 URLSession 在此模块；iOS 上在 Foundation
#endif

struct MGError: LocalizedError {
    var code: String?
    var message: String
    var errorDescription: String? { message }
}

/// capi 网关返回结构：{ req_id, err_resp:{code,msg,desc}, data:{...} } 或 { req_id, data:{...} }
struct MGEnvelope<T: Decodable>: Decodable {
    let req_id: String?
    let err_resp: ErrResp?
    let data: T?

    struct ErrResp: Decodable {
        let code: String?
        let msg: String?
        let desc: String?
    }
}

final class MGClient {
    static let shared = MGClient()
    var token: String?

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 25
        c.httpAdditionalHeaders = ["Accept": "application/json"]
        return URLSession(configuration: c)
    }()

    /// path 使用相对路径，例如 "user/2.0/findBoundVehicleList"（签名时也用它，不含 /app-mp）
    func post(path: String, payload: [String: Any] = [:]) async throws -> Data {
        var body = OrderedJSON()
        // 业务字段按调用方给定顺序（对应 Gson 字段声明顺序）
        for (k, v) in payload { body.set(k, v) }
        // 原实现：序列化前把 nonce 塞进同一个 map，追加在末尾
        body.set("nonce", MGSign.makeNonce())

        let dataJSON = try MGClient.compactJSON(body)
        let ts = String(Int(Date().timeIntervalSince1970 * 1000))

        var req = URLRequest(url: URL(string: MGConfig.apiHost + MGConfig.apiBase + "/" + path)!)
        req.httpMethod = "POST"
        req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.setValue(ts, forHTTPHeaderField: "timestamp")
        req.setValue(MGConfig.appType, forHTTPHeaderField: "app-type")
        req.setValue(MGSign.sign(path: path, timestamp: ts, data: dataJSON), forHTTPHeaderField: "sign")
        req.setValue(MGConfig.brandCode, forHTTPHeaderField: "brandCode")
        req.setValue(MGConfig.appId, forHTTPHeaderField: "appId")
        if let token { req.setValue(token, forHTTPHeaderField: "token") }

        // 保序构造外层 {"data": "..."}，data 必须是字符串而非对象
        var outer = OrderedJSON()
        outer.set("data", dataJSON)
        req.httpBody = Data(try MGClient.compactJSON(outer).utf8)

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw MGError(message: "服务器返回异常：\((resp as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        return data
    }

    func decode<T: Decodable>(_ type: T.Type, path: String, payload: [String: Any] = [:]) async throws -> T {
        let raw = try await post(path: path, payload: payload)
        let env = try JSONDecoder().decode(MGEnvelope<T>.self, from: raw)
        if let e = env.err_resp, let code = e.code, code != "0" {
            throw MGError(code: code, message: e.msg ?? e.desc ?? "请求失败(\(code))")
        }
        guard let value = env.data else {
            throw MGError(message: "响应缺少 data 字段")
        }
        return value
    }

    /// 与 Gson 一致的紧凑 JSON。
    /// Gson 按字段声明顺序输出、不排序、不加空格；这里保留传入顺序。
    static func compactJSON(_ obj: Any) throws -> String {
        if let ordered = obj as? OrderedJSON {
            let parts = ordered.pairs.map { "\(quote($0.key)):\((try? compactJSON($0.value)) ?? "null")" }
            return "{" + parts.joined(separator: ",") + "}"
        }
        if let dict = obj as? [String: Any] {
            let parts = dict.keys.sorted().map { k -> String in
                "\(quote(k)):\(try! compactJSON(dict[k]!))"
            }
            return "{" + parts.joined(separator: ",") + "}"
        }
        if let arr = obj as? [Any] {
            return "[" + arr.map { try! compactJSON($0) }.joined(separator: ",") + "]"
        }
        if let s = obj as? String { return quote(s) }
        if let n = obj as? NSNumber { return n.stringValue }
        if obj is NSNull { return "null" }
        let d = try JSONSerialization.data(withJSONObject: obj, options: [.fragmentsAllowed])
        return String(data: d, encoding: .utf8) ?? "null"
    }

    private static func quote(_ s: String) -> String {
        var out = "\""
        for ch in s.unicodeScalars {
            switch ch {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if ch.value < 0x20 {
                    out += String(format: "\\u%04x", ch.value)
                } else {
                    out.unicodeScalars.append(ch)
                }
            }
        }
        return out + "\""
    }
}