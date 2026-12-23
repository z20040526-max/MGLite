import Foundation

/// 自检入口：与 Java/Python 参照值逐字节比对签名。
/// 在 Xcode 里把此文件加入 target，或在 App 启动时调用 SelfTest.run()。
enum SelfTest {
    struct Case {
        let path: String
        let timestamp: String
        let data: String
        let expected: String
    }

    /// 参照值来自 Java 原实现（SignUtils 等价复刻）与 Python 实现，
    /// 两者在 6 组用例上输出完全一致（含中文与 UUID 长串）。
    static let cases: [Case] = [
        .init(path: "/app-mp/vp/1.1/requestLock", timestamp: "1700000000000",
              data: #"{"nonce":"93721c4c-abc"}"#,
              expected: "p52fuAjMzkrzPmJxFK4OY/KF3n7QaPPaWwk4Tf/oXrU="),
        .init(path: "/app-mp/user/2.0/findBoundVehicleList", timestamp: "1755000000000",
              data: #"{"nonce":"n","vin":"LSJW74C90NZ000001"}"#,
              expected: "q05dcKCBzJPartNZlavmGhSMPzJZHJHMo9KOg7oiqtU="),
        .init(path: "/app-mp/charge/1.0/getCommandStatus", timestamp: "9999999999999",
              data: "{}",
              expected: "volsi9V28GyNXgAZM+oFqgMOAeDdsLnioWfhUnkmy3c="),
        .init(path: "/a", timestamp: "1", data: "A",
              expected: "RWovfW3Ujl4NnIy8/IKzIXP2wnHnw6UaAbOvhSWuIh0="),
        .init(path: "/app-mp/tspproxy/1.0/sendPOI", timestamp: "1700000000001",
              data: #"{"name":"上海外滩","lat":31.24}"#,
              expected: "uPeqEBCClMW6HBhEs2oy6TnFQ0CkKa82UY7Tw0ISP2I="),
        .init(path: "/app-mp/vp/1.2/getVehicleStatus", timestamp: "1700000000123",
              data: #"{"nonce":"93721c4cc37640a29a1abf4e8f3a2b1c-4d5e-6f70-8190-aabbccddeeff"}"#,
              expected: "inSNcQ03f+H1D+buevkui9sywsR2Q7jQEz/sCby/anU="),
    ]

    /// 返回 (通过数, 总数, 失败详情)
    @discardableResult
    static func run(verbose: Bool = true) -> (pass: Int, total: Int, failures: [String]) {
        var ok = 0
        var fails: [String] = []
        for c in cases {
            let got = MGSign.sign(path: c.path, timestamp: c.timestamp, data: c.data)
            if got == c.expected {
                ok += 1
            } else {
                fails.append("\(c.path)\n  want \(c.expected)\n  got  \(got)")
            }
            if verbose {
                print(got == c.expected ? "PASS \(c.path)" : "FAIL \(c.path)")
            }
        }
        if verbose {
            print("—— 签名自检 \(ok)/\(cases.count) ——")
        }
        return (ok, cases.count, fails)
    }
}