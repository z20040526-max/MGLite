import Foundation

/// 从 MG Live 2.3.1 (com.saicmotor.mg) 还原的品牌配置
enum MGConfig {
    static let apiHost   = "https://capi-pv.saicmotor.com"
    static let apiBase   = "/app-mp"

    /// VehicleCoreConstant: BRAND_MG == 3 生产分支
    static let appType   = "mgapp"
    static let privateKey = "93721c4cc37640a29a1abf4e"
    static let brandCode = "2"
    static let appId     = "MG"
}