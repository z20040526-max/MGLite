import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 真实车控客户端：复刻 app-vc.z-onesoft.com 的调用方式
///
/// 全部字段与字节布局来自 SSL_write 明文抓包，签名已用真实样本 3/3 验证。
final class ZGClient {
    static let shared = ZGClient()

    var token: String?          // Bearer JWT
    var vin: String?
    var deviceId: String = ""

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 25
        return URLSession(configuration: c)
    }()

    // MARK: - 通用请求

    /// path 必须是「不含 query」的路径部分（签名用），query 单独拼到 URL
    private func request(method: String, path: String, query: String = "",
                         body: String? = nil) async throws -> Data {
        let ts = String(Int(Date().timeIntervalSince1970 * 1000))
        let nonce = ZGSign.makeNonce(timestamp: ts)
        let sign = ZGSign.sign(nonce: nonce, method: method, path: path,
                               timestamp: ts, appKey: ZGConfig.appKey,
                               appSecret: ZGConfig.appSecret)

        var urlStr = ZGConfig.host + path
        if !query.isEmpty { urlStr += "?" + query }
        guard let url = URL(string: urlStr) else { throw MGError(message: "URL 非法") }

        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue(ZGConfig.brand,        forHTTPHeaderField: "t-brand")
        r.setValue(ZGConfig.channel,      forHTTPHeaderField: "t-channel")
        r.setValue(ZGConfig.tenantCode,   forHTTPHeaderField: "t-tenantcode")
        r.setValue(ZGConfig.userName,     forHTTPHeaderField: "t-username")
        r.setValue(ZGConfig.sdkName,      forHTTPHeaderField: "sdk-version-name")
        r.setValue(ZGConfig.sdkCode,      forHTTPHeaderField: "sdk-version-code")
        r.setValue(ZGConfig.xVersion,     forHTTPHeaderField: "x-v")
        r.setValue("2",                   forHTTPHeaderField: "t-usertype")
        r.setValue("app",                 forHTTPHeaderField: "x-source")
        r.setValue("1",                   forHTTPHeaderField: "t-osversion")
        r.setValue("16",                  forHTTPHeaderField: "t-deviceversion")
        r.setValue("2",                   forHTTPHeaderField: "t-devicetype")
        r.setValue("1",                   forHTTPHeaderField: "t-devicescreen")
        r.setValue("Android",             forHTTPHeaderField: "t-platform")
        r.setValue(deviceId,              forHTTPHeaderField: "t-deviceid")
        r.setValue(path,                  forHTTPHeaderField: "path")
        r.setValue(ts,                    forHTTPHeaderField: "x-timestamp")
        r.setValue(nonce,                 forHTTPHeaderField: "x-nonce")
        r.setValue(sign,                  forHTTPHeaderField: "x-sign")
        r.setValue(ZGConfig.appKey,       forHTTPHeaderField: "x-appkey")
        if let vin { r.setValue(vin, forHTTPHeaderField: "vin") }
        if let token { r.setValue("Bearer " + token, forHTTPHeaderField: "x-token") }

        if let body {
            r.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            r.httpBody = Data(body.utf8)
        }

        let (data, resp) = try await session.data(for: r)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw MGError(message: "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        return data
    }

    // MARK: - 车控

    /// 解锁 / 锁车。返回用于轮询的 eventId（即请求 timestamp）
    @discardableResult
    func control(lock: Bool) async throws -> Int64 {
        guard let vin else { throw MGError(message: "未设置 VIN") }
        let ts = Int64(Date().timeIntervalSince1970 * 1000)
        let body = lock ? LockRequest.lock(vin: vin, ts: ts)
                        : LockRequest.unlock(vin: vin, ts: ts)
        _ = try await request(method: "POST",
                              path: "/cvcc/controlDetail/lock",
                              body: body.jsonBody())
        return ts
    }

    /// 轮询车控执行结果
    func controlResult(eventId: Int64) async throws -> Data {
        guard let vin else { throw MGError(message: "未设置 VIN") }
        let q = "clientId=\(vin)&eventId=\(eventId)"
        return try await request(method: "GET",
                                 path: "/cvcc/controlDetail/vcResult",
                                 query: q)
    }

    /// 当前车辆信息（实测路径）
    func currentVehicle() async throws -> Data {
        try await request(method: "POST", path: "/car/api/app/currentVehicle")
    }

    /// 里程
    func mileage() async throws -> Data {
        guard let vin else { throw MGError(message: "未设置 VIN") }
        return try await request(method: "GET", path: "/car/mileage/getByVin",
                                 query: "vin=\(vin)")
    }
}