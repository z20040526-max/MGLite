import SwiftUI

final class CarStore: ObservableObject {
    @Published var vehicles: [VehicleBrief] = []
    @Published var status: VehicleStatus?
    @Published var busy = false
    @Published var message: String?
    @Published var isDemo = true
    @Published var connected = false

    private var service: MGServiceProtocol = MGDemoService()
    var current: VehicleBrief? { vehicles.first }

    @MainActor func useReal(token: String) {
        MGClient.shared.token = token
        service = MGService()
        isDemo = false
        Task { await refresh() }
    }

    @MainActor func refresh() async {
        busy = true
        defer { busy = false }
        do {
            if vehicles.isEmpty {
                vehicles = try await service.fetchVehicles()
            }
            guard let vin = current?.vin else { return }
            status = try await service.fetchStatus(vin: vin)
            connected = !isDemo
            message = nil
        } catch {
            message = (error as? MGError)?.message ?? error.localizedDescription
            connected = false
        }
    }

    @MainActor func run(_ cmd: MGCommand) async {
        guard let vin = current?.vin else { return }
        busy = true
        defer { busy = false }
        do {
            let id = try await service.send(cmd, vin: vin)
            message = id.isEmpty ? "已下发：\(cmd.title)" : "已下发：\(cmd.title)  (\(id))"
            await refresh()
        } catch {
            message = (error as? MGError)?.message ?? error.localizedDescription
        }
    }
}