import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking   // Linux 上 URLSession 在此模块；iOS 上在 Foundation
#endif

/// 真实车控网关配置 —— 全部来自对 MG Live 2.3.1 的运行时观测（SSL_write 明文抓包）
///
/// 观测来源：154 条真实 HTTPS 请求，Host = app-vc.z-onesoft.com
/// 注意：这与 com.saicmotor.mg 里的 capi-pv.saicmotor.com 是两套不同网关，
///       本机实测走的是 z-onesoft 这一套。
enum ZGConfig {
    static let host        = "https://app-vc.z-onesoft.com"
    static let appKey      = "a253c4c1a5e54a21826d1a6fa87b21b8"
    static let brand       = "MG"
    static let tenantCode  = "R_Tenant"       // 观测值
    static let channel     = "APP"
    static let sdkName     = "1.0.0"
    static let sdkCode     = "1382"
    static let xVersion    = "4.0.0"
    static let userName    = "yzc"            // 观测值，登录后可动态设置

    /// appSecret —— 已由真实抓包验证
    ///
    /// 来源：libsecurityGuard.so（SHA-256 0b7a9982…0695）内含的 32 位 hex 常量，
    /// 逐个对真实请求签名试算得出。验证方式：用该值对三条不同接口的真实
    /// (nonce, timestamp, method, path, appKey, x-sign) 重算，3/3 全部命中。
    static let appSecret = "6a09bb55e9fe48a5a4c373c58b2f5f2b"
}

/// 复刻 com.zone.tsp.security.SignUtil.getAuthorization 的签名格式
///
/// Java 原文：
///   msg = p0 + "\n" + p3 + "\n" + p1 + "\n" + p2 + "\n" + p4
///   其中 p0=nonce, p1=method, p2=path, p3=timestamp, p4=appKey
///   x-sign = Base64(HmacSHA256(msg, appSecret), NO_WRAP)
enum ZGSign {
    static func sign(nonce: String, method: String, path: String,
                     timestamp: String, appKey: String, appSecret: String) -> String {
        let msg = nonce + "\n" + timestamp + "\n" + method + "\n" + path + "\n" + appKey
        let mac = MGSign.hmacSHA256(message: Data(msg.utf8), key: Data(appSecret.utf8))
        return Data(mac).base64EncodedString(options: [])   // NO_WRAP
    }

    /// nonce = 时间戳 + 20 位随机小写字母数字（SignUtil.generateRandomNumSmallLetter(0x14)）
    static func makeNonce(timestamp: String) -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let rand = String((0..<20).map { _ in chars.randomElement()! })
        return timestamp + rand
    }
}

// MARK: - Token 时效检查
//
// 实测：真实 token 为 JWT，payload 含 iat / exp，
// 签发 2026-12-23 19:16:13，过期 2026-12-30 19:16:13，有效期 7 天。
// 过期后必须重新登录手机端换取新 token，签名本身不受影响。
enum ZGToken {
    enum State {
        case valid(remainingHours: Int)
        case expiringSoon(remainingHours: Int)
        case expired
        case unparsable
    }

    /// 解析 JWT 的 exp（不校验签名，仅用于时效提示）
    static func state(of jwt: String) -> State {
        let parts = jwt.split(separator: ".")
        guard parts.count == 3 else { return .unparsable }
        var body = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while body.count % 4 != 0 { body += "=" }
        guard let data = Data(base64Encoded: body),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = obj["exp"] as? Double else { return .unparsable }
        let remain = Int(exp - Date().timeIntervalSince1970)
        if remain <= 0 { return .expired }
        let hours = remain / 3600
        return hours < 24 ? .expiringSoon(remainingHours: hours) : .valid(remainingHours: hours)
    }
}
