
import SwiftUI

struct DashboardView: View {
    @StateObject private var monitor = SystemMonitor()
    @StateObject private var network = NetworkChecker()
    @State private var checkedItems: Set<Int> = []

    private let checklist = [
        "Tháo ốp lưng nếu máy đang nóng",
        "Rút sạc trong lúc chơi game nặng",
        "Đóng tải xuống và cập nhật đang chạy",
        "Giảm độ sáng màn hình vừa đủ nhìn",
        "Dùng Wi-Fi ổn định, đứng gần router",
        "Đặt iPhone ở nơi thoáng mát"
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.035, green: 0.045, blue: 0.10),
                    Color(red: 0.08, green: 0.055, blue: 0.17)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    thermalCard

                    HStack(spacing: 12) {
                        metricCard(
                            title: "PIN",
                            value: monitor.batteryText,
                            caption: monitor.batteryStateText,
                            icon: "battery.100"
                        )

                        metricCard(
                            title: "TIẾT KIỆM PIN",
                            value: monitor.lowPowerMode ? "Bật" : "Tắt",
                            caption: "Low Power Mode",
                            icon: "leaf"
                        )
                    }

                    networkCard
                    checklistCard
                    tipsCard

                    Text("NOVA chỉ đọc các trạng thái iOS cho phép. Ứng dụng không thể ép xung, tự làm mát phần cứng hoặc giải phóng RAM của ứng dụng khác.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.48))
                        .padding(.horizontal, 4)
                        .padding(.bottom, 24)
                }
                .padding(18)
            }
        }
        .onAppear {
            monitor.refresh()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("NOVA")
                    .font(.system(size: 34, weight: .black, design: .rounded))

                Text("GAME BOOSTER")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.cyan)

                Text("Bảng điều khiển iPhone XS")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer()

            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.cyan)
                .frame(width: 66, height: 66)
                .background(
                    .cyan.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 20)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(.cyan.opacity(0.25), lineWidth: 1)
                )
        }
        .padding(.top, 8)
    }

    // MARK: - Thermal Card

    private var thermalCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    "TÌNH TRẠNG NHIỆT",
                    systemImage: "thermometer.medium"
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.65))

                Spacer()

                Circle()
                    .fill(thermalColor)
                    .frame(width: 9, height: 9)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(monitor.thermalTitle)
                    .font(.system(size: 28, weight: .bold, design: .rounded))

                Spacer()

                Text("iOS Thermal State")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.4))
            }

            Text(monitor.thermalAdvice)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))

            Button {
                monitor.refresh()
            } label: {
                Label(
                    "Cập nhật trạng thái",
                    systemImage: "arrow.clockwise"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    .white.opacity(0.09),
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color.cyan.opacity(0.16),
                    Color.blue.opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 20)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(.cyan.opacity(0.2), lineWidth: 1)
        )
    }

    private var thermalColor: Color {
        switch monitor.thermalState {
        case .nominal:
            return .green
        case .fair:
            return .yellow
        case .serious:
            return .orange
        case .critical:
            return .red
        @unknown default:
            return .gray
        }
    }

    // MARK: - Metric Card

    private func metricCard(
        title: String,
        value: String,
        caption: String,
        icon: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.55))

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))

            Text(caption)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            .white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(.white.opacity(0.07), lineWidth: 1)
        )
    }

    // MARK: - Network Card

    private var networkCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(
                "KIỂM TRA KẾT NỐI",
                systemImage: "wifi"
            )
            .font(.caption.weight(.bold))
            .foregroundStyle(.white.opacity(0.6))

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(network.result)
                        .font(.system(size: 25, weight: .bold, design: .rounded))

                    Text(network.detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.48))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button {
                    network.check()
                } label: {
                    Image(systemName: network.isChecking ? "hourglass" : "arrow.clockwise")
                        .font(.title3.bold())
                        .foregroundStyle(.black)
                        .frame(width: 48, height: 48)
                        .background(
                            Color.cyan,
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                }
                .disabled(network.isChecking)
            }
        }
        .padding(18)
        .background(
            .white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 18)
        )
    }

    // MARK: - Checklist Card

    private var checklistCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("CHUẨN BỊ TRƯỚC KHI CHƠI")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.6))

                Spacer()

                Text("\(checkedItems.count)/\(checklist.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.cyan)
            }

            ForEach(checklist.indices, id: \.self) { index in
                Button {
                    if checkedItems.contains(index) {
                        checkedItems.remove(index)
                    } else {
                        checkedItems.insert(index)
                    }
                } label: {
                    HStack(spacing: 11) {
                        Image(
                            systemName: checkedItems.contains(index)
                                ? "checkmark.circle.fill"
                                : "circle"
                        )
                        .foregroundStyle(
                            checkedItems.contains(index)
                                ? .cyan
                                : .white.opacity(0.35)
                        )

                        Text(checklist[index])
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.88))

                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(
            .white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 18)
        )
    }

    // MARK: - Tips Card

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                "MẸO RIÊNG CHO IPHONE XS",
                systemImage: "lightbulb"
            )
            .font(.caption.weight(.bold))
            .foregroundStyle(.cyan)

            tip("Tránh vừa sạc vừa chơi game 3D nặng; đây là cách đơn giản để giảm nhiệt.")

            tip("Nếu máy nóng rõ rệt, tạm dừng game và để nguội tự nhiên. Không cho máy vào tủ lạnh.")

            tip("Cập nhật game và iOS lên phiên bản ổn định; khởi động lại máy nếu có hiện tượng đơ kéo dài.")

            tip("Chế độ nguồn điện thấp có thể giảm hoạt động nền nhưng cũng có thể ảnh hưởng hiệu năng; hãy thử tắt khi chơi game cần FPS cao.")
        }
        .padding(18)
        .background(
            .white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 18)
        )
    }

    // MARK: - Tip Row

    private func tip(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "checkmark")
                .font(.caption.bold())
                .foregroundStyle(.cyan)
                .padding(.top, 3)

            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
