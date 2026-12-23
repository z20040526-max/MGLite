import Foundation

// MARK: - 车辆

struct VehicleBrief: Decodable, Identifiable, Hashable {
    var vin: String
    var nickName: String?
    var plateNo: String?
    var seriesName: String?
    var modelName: String?
    var id: String { vin }

    enum CodingKeys: String, CodingKey {
        case vin, nickName, plateNo, seriesName, modelName
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        vin = (try? c.decode(String.self, forKey: .vin)) ?? ""
        nickName = try? c.decodeIfPresent(String.self, forKey: .nickName)
        plateNo = try? c.decodeIfPresent(String.self, forKey: .plateNo)
        seriesName = try? c.decodeIfPresent(String.self, forKey: .seriesName)
        modelName = try? c.decodeIfPresent(String.self, forKey: .modelName)
    }

    var displayName: String { nickName?.isEmpty == false ? nickName! : (modelName ?? "我的 MG") }
}

/// user/2.0/findBoundVehicleList 的返回容器（字段名做宽松解析）
struct BoundVehicleList: Decodable {
    var list: [VehicleBrief]

    enum CodingKeys: String, CodingKey { case vehicleList, list, dataList }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        list = (try? c.decodeIfPresent([VehicleBrief].self, forKey: .vehicleList))
            ?? (try? c.decodeIfPresent([VehicleBrief].self, forKey: .list))
            ?? (try? c.decodeIfPresent([VehicleBrief].self, forKey: .dataList))
            ?? []
    }
}

// MARK: - 车辆状态

struct VehicleStatus: Decodable {
    var isLocked: Bool?
    var acOn: Bool?
    var acTemp: Double?
    var batterySoc: Int?
    var rangeKm: Int?
    var isCharging: Bool?
    var doorsOpen: Bool?
    var windowsOpen: Bool?

    enum CodingKeys: String, CodingKey {
        case lockStatus, doorLockStatus, isLocked
        case acStatus, isAcOn, acOn
        case acTemperature, acTemp
        case soc, batterySoc, powerPercent
        case residualMileage, range, rangeKm
        case chargeStatus, isCharging
        case doorStatus, doorsOpen
        case windowStatus, windowsOpen
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func bool(_ k: CodingKeys) -> Bool? {
            if let b = try? c.decodeIfPresent(Bool.self, forKey: k) { return b }
            if let i = try? c.decodeIfPresent(Int.self, forKey: k) { return i != 0 }
            if let s = try? c.decodeIfPresent(String.self, forKey: k) {
                return ["1", "true", "on", "locked", "close"].contains(s.lowercased())
            }
            return nil
        }
        func num(_ k: CodingKeys) -> Double? {
            if let v = try? c.decodeIfPresent(Double.self, forKey: k) { return v }
            if let v = try? c.decodeIfPresent(String.self, forKey: k) { return Double(v) }
            return nil
        }
        isLocked = bool(.lockStatus) ?? bool(.doorLockStatus) ?? bool(.isLocked)
        acOn = bool(.acStatus) ?? bool(.isAcOn) ?? bool(.acOn)
        acTemp = num(.acTemperature) ?? num(.acTemp)
        batterySoc = num(.soc).map { Int($0) } ?? num(.batterySoc).map { Int($0) } ?? num(.powerPercent).map { Int($0) }
        rangeKm = num(.residualMileage).map { Int($0) } ?? num(.range).map { Int($0) } ?? num(.rangeKm).map { Int($0) }
        isCharging = bool(.chargeStatus) ?? bool(.isCharging)
        doorsOpen = bool(.doorStatus) ?? bool(.doorsOpen)
        windowsOpen = bool(.windowStatus) ?? bool(.windowsOpen)
    }
}

// MARK: - 车控指令

enum MGCommand: String, CaseIterable, Hashable {
    case lock        = "vp/1.1/requestLock"
    case unlock      = "vp/1.1/requestUnlockVehicle"
    case acOn        = "vp/1.1/requestTurnOnAc"
    case acOff       = "vp/1.1/requestTurnOffAc"
    case findCar     = "vp/1.1/requestFindVehicle"
    case openBoot    = "vp/1.1/requestUnlockBoot"
    case openWindow  = "vp/1.1/requestOpenWindow"
    case closeWindow = "vp/1.1/requestCloseWindow"

    var title: String {
        switch self {
        case .lock: return "锁车"
        case .unlock: return "解锁"
        case .acOn: return "开空调"
        case .acOff: return "关空调"
        case .findCar: return "寻车"
        case .openBoot: return "开后备箱"
        case .openWindow: return "开车窗"
        case .closeWindow: return "关车窗"
        }
    }

    var symbol: String {
        switch self {
        case .lock: return "lock.fill"
        case .unlock: return "lock.open.fill"
        case .acOn, .acOff: return "snowflake"
        case .findCar: return "light.max"
        case .openBoot: return "car.fill"
        case .openWindow, .closeWindow: return "wind"
        }
    }
}