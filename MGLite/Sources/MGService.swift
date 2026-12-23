import Foundation

protocol MGServiceProtocol {
    func fetchVehicles() async throws -> [VehicleBrief]
    func fetchStatus(vin: String) async throws -> VehicleStatus
    func send(_ cmd: MGCommand, vin: String) async throws -> String
}

// MARK: - 真实接口

final class MGService: MGServiceProtocol {
    /// VIN 通过 user/2.0/findBoundVehicleList 获取
    func fetchVehicles() async throws -> [VehicleBrief] {
        let list = try await MGClient.shared.decode(BoundVehicleList.self,
                                                   path: "user/2.0/findBoundVehicleList")
        return list.list
    }

    func fetchStatus(vin: String) async throws -> VehicleStatus {
        // 字段顺序对应 Gson 序列化顺序：vin 在前
        var body = OrderedJSON()
        body.set("vin", vin)
        return try await MGClient.shared.decode(VehicleStatus.self,
                                               path: "vp/1.2/getVehicleStatus",
                                               payload: Dictionary(uniqueKeysWithValues: body.pairs))
    }

    /// 车控请求体：VehicleCommandRequest { vin, auth_code, auth_type, control_time }
    private func commandBody(vin: String) -> [String: Any] {
        var b = OrderedJSON()
        b.set("vin", vin)
        b.set("auth_type", "0")        // 普通远程控制
        b.set("control_time", Int(Date().timeIntervalSince1970))
        return Dictionary(uniqueKeysWithValues: b.pairs.map { ($0.key, $0.value) })
    }

    func send(_ cmd: MGCommand, vin: String) async throws -> String {
        struct R: Decodable { let command_id: String?; let commandId: String? }
        let r = try await MGClient.shared.decode(R.self, path: cmd.rawValue,
                                                payload: commandBody(vin: vin))
        return r.command_id ?? r.commandId ?? ""
    }
}

// MARK: - Demo（无登录时用于看界面）

final class MGDemoService: MGServiceProtocol {
    private let vin = "LSJWDEMO000000001"
    private var locked = true
    private var ac = false

    func fetchVehicles() async throws -> [VehicleBrief] {
        try await Task.sleep(nanoseconds: 400_000_000)
        let json = """
        {"vin":"\(vin)","nickName":"我的 MG4","modelName":"MG4 EV","plateNo":"沪A·88888"}
        """
        return [try JSONDecoder().decode(VehicleBrief.self, from: Data(json.utf8))]
    }

    func fetchStatus(vin: String) async throws -> VehicleStatus {
        try await Task.sleep(nanoseconds: 300_000_000)
        let json = """
        {"isLocked":\(locked),"acOn":\(ac),"acTemp":22,"batterySoc":78,
         "rangeKm":402,"isCharging":false,"doorsOpen":false,"windowsOpen":false}
        """
        return try JSONDecoder().decode(VehicleStatus.self, from: Data(json.utf8))
    }

    func send(_ cmd: MGCommand, vin: String) async throws -> String {
        try await Task.sleep(nanoseconds: 600_000_000)
        switch cmd {
        case .lock: locked = true
        case .unlock: locked = false
        case .acOn: ac = true
        case .acOff: ac = false
        default: break
        }
        return "DEMO-\(Int.random(in: 100000...999999))"
    }
}