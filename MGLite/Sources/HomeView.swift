import SwiftUI

/// 主界面：一屏看完，只有车、状态、五个大按钮。
/// 设计取舍：去掉 MG Live 的多层卡片和商城入口，只留下你每天真会点的东西。
struct HomeView: View {
    @StateObject private var store = CarStore()
    @State private var showToken = false
    @State private var tokenInput = ""

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0B0E14), Color(hex: 0x111827)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    header
                    if let car = store.current {
                        carCard(car)
                        statusRow
                        controlGrid
                    } else {
                        placeholder
                    }
                    if let msg = store.message {
                        Text(msg)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await store.refresh() }
        }
        .preferredColorScheme(.dark)
        .task { await store.refresh() }
        .sheet(isPresented: $showToken) { tokenSheet }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("MG").font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(store.isDemo ? "演示模式" : "已连接车辆")
                    .font(.caption).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button {
                showToken = true
            } label: {
                Image(systemName: store.isDemo ? "key" : "person.crop.circle.badge.checkmark")
                    .font(.title3)
                    .padding(10)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .tint(.white)
        }
        .padding(.top, 8)
    }

    // MARK: 车辆卡

    private func carCard(_ car: VehicleBrief) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(car.displayName)
                        .font(.title2.weight(.semibold)).foregroundStyle(.white)
                    Text(car.plateNo ?? car.vin)
                        .font(.caption.monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Image(systemName: "car.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white.opacity(0.85))
            }

            if let s = store.status {
                HStack(spacing: 10) {
                    metric("电量", "\(s.batterySoc ?? 0)%", "bolt.fill",
                           Color(hex: 0x4ADE80))
                    metric("续航", "\(s.rangeKm ?? 0)", "arrow.triangle.turn.up.right.diamond.fill",
                           Color(hex: 0x60A5FA))
                    metric(s.isLocked == true ? "已锁" : "未锁", "",
                           s.isLocked == true ? "lock.fill" : "lock.open.fill",
                           s.isLocked == true ? Color(hex: 0xA78BFA) : Color(hex: 0xFBBF24))
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1))
        )
    }

    private func metric(_ label: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundStyle(color)
            if !value.isEmpty {
                Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            }
            Text(label).font(.caption).foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.white.opacity(0.05), in: Capsule())
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            if store.status?.acOn == true {
                pill("空调 22°C", "snowflake", Color(hex: 0x38BDF8))
            }
            if store.status?.isCharging == true {
                pill("充电中", "battery.100.bolt", Color(hex: 0x4ADE80))
            }
            Spacer()
        }
    }

    private func pill(_ t: String, _ i: String, _ c: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: i).font(.caption2)
            Text(t).font(.caption.weight(.medium))
        }
        .foregroundStyle(c)
        .padding(.horizontal, 11).padding(.vertical, 6)
        .background(c.opacity(0.12), in: Capsule())
    }

    // MARK: 控制

    /// 两列大按钮，带按压态与忙碌禁用；点到就发指令，不用二次确认对话框。
    private var controlGrid: some View {
        let items: [MGCommand] = [.lock, .unlock, .acOn, .acOff, .findCar, .openBoot]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                   GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(items, id: \.self) { cmd in
                Button {
                    Task { await store.run(cmd) }
                } label: {
                    VStack(spacing: 10) {
                        Image(systemName: cmd.symbol)
                            .font(.system(size: 26, weight: .medium))
                        Text(cmd.title).font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.white.opacity(0.07))
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(PressShrink())
                .disabled(store.busy)
                .opacity(store.busy ? 0.5 : 1)
            }
        }
    }

    private var placeholder: some View {
        VStack(spacing: 12) {
            ProgressView().tint(.white)
            Text("正在读取车辆…").font(.footnote).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity).padding(.vertical, 80)
    }

    // MARK: 登录

    private var tokenSheet: some View {
        NavigationStack {
            Form {
                Section("接入真实车辆") {
                    TextField("粘贴 MG Live 的 token", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Button("连接") {
                        let t = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        store.useReal(token: t)
                        showToken = false
                    }
                    if !store.isDemo {
                        Button("退回演示模式", role: .destructive) {
                            store.isDemo = true
                            showToken = false
                        }
                    }
                } footer: {
                    Text("token 只保存在本机钥匙串；不上传任何第三方。")
                }
            }
            .navigationTitle("账号")
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("关闭") { showToken = false }
            } }
        }
    }
}

struct PressShrink: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}