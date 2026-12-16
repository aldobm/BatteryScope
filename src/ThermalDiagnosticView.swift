import SwiftUI

// MARK: - Custom Geometric Shapes for Diagnostic Cards

public struct HexagonShape: Shape {
    public func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for i in 0..<6 {
            let angle = (Double(i) * 60.0 - 30.0) * .pi / 180.0
            let pt = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

public struct DiamondShape: Shape {
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

public struct ShieldShape: Shape {
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.22))
        path.addLine(to: CGPoint(x: rect.maxX * 0.88, y: rect.height * 0.72))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX * 0.12, y: rect.height * 0.72))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.height * 0.22))
        path.closeSubpath()
        return path
    }
}

// MARK: - Thermal & System Diagnostic View

public struct ThermalDiagnosticView: View {
    @ObservedObject var service = ThermalDiagnosticService.shared
    @ObservedObject var locMgr = LocalizationManager.shared
    
    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // 1. Hero Thermal Summary Card
            heroBanner
            
            // 2. Grid of Diagnostic Cards (Icon + Color + Distinct Shape)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(loc("thermal_causes_header"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Text(loc("thermal_causes_sub"))
                        .font(.system(size: 11))
                        .foregroundColor(Color.textMuted)
                }
                
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(service.cards) { card in
                        ThermalCauseCardView(card: card)
                    }
                }
            }
            
            // 3. Top Active Heat-Generating Processes
            topProcessesSection
        }
        .onAppear {
            service.runDiagnostic()
        }
    }
    
    private var heroBanner: some View {
        HStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(service.overallSeverity.color.opacity(0.16))
                    .frame(width: 72, height: 72)
                Circle()
                    .strokeBorder(service.overallSeverity.color.opacity(0.65), lineWidth: 2)
                    .frame(width: 72, height: 72)
                Image(systemName: service.overallSeverity == .optimal ? "snowflake" : "flame.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(service.overallSeverity.color)
                    .shadow(color: service.overallSeverity.color.opacity(0.6), radius: 8)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(service.overallHeadline)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    
                    Text(service.thermalStateLabel.uppercased())
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(service.overallSeverity.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(service.overallSeverity.color.opacity(0.18))
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(service.overallSeverity.color.opacity(0.5), lineWidth: 1))
                }
                
                Text(service.overallSummary)
                    .font(.system(size: 12))
                    .foregroundColor(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                
                HStack(spacing: 18) {
                    Label(String(format: "%.1f °C", service.virtualTempC > 0 ? service.virtualTempC : service.batteryTempC), systemImage: "thermometer.medium")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.liquidCyan)
                    
                    Label(String(format: "%.0f%% CPU", service.totalCpuUsage), systemImage: "cpu")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.liquidAmber)
                    
                    Label("\(service.uptimeDays)d \(service.uptimeHours)h", systemImage: "clock.fill")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.textSecondary)
                }
                .padding(.top, 2)
            }
            
            Spacer()
            
            Button(action: {
                service.runDiagnostic()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .bold))
                    Text(loc("thermal_rescan_btn"))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    LinearGradient(colors: [Color.liquidPink, Color.liquidPurple], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .clipShape(Capsule())
                .shadow(color: Color.liquidPink.opacity(0.4), radius: 6)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .liquidGlassCard(cornerRadius: 20, glowColor: service.overallSeverity.color.opacity(0.3))
    }
    
    private var topProcessesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "waveform.path.ecg")
                    .foregroundColor(Color.liquidPink)
                Text(loc("thermal_top_procs_title"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Spacer()
                Text(loc("thermal_top_procs_sub"))
                    .font(.system(size: 11))
                    .foregroundColor(Color.textMuted)
            }
            
            VStack(spacing: 8) {
                ForEach(service.topProcesses) { proc in
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: proc.colorHex).opacity(0.18))
                                .frame(width: 30, height: 30)
                            Image(systemName: proc.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color(hex: proc.colorHex))
                        }
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(proc.name)
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("PID \(proc.id) • \(proc.category)")
                                .font(.system(size: 10.5))
                                .foregroundColor(Color.textMuted)
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 14) {
                            Text(String(format: "%.1f%% RAM", proc.memPercent))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(Color.textSecondary)
                            
                            Text(String(format: "%.1f%% CPU", proc.cpuPercent))
                                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                .foregroundColor(proc.cpuPercent >= 20 ? Color.liquidPink : (proc.cpuPercent >= 8 ? Color.liquidAmber : Color.liquidCyan))
                                .frame(width: 82, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(hex: "0A0414").opacity(0.48))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
                }
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 18)
    }
}

// MARK: - Individual Diagnostic Card with Representative Icon, Color & Geometric Shape

public struct ThermalCauseCardView: View {
    let card: ThermalCauseCard
    
    private var accentColor: Color { Color(hex: card.colorHex) }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                shapedIconBadge
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title)
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(card.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(Color.textMuted)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Text(card.severity.badgeLabel)
                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                    .foregroundColor(card.severity.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(card.severity.color.opacity(0.16))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(card.severity.color.opacity(0.45), lineWidth: 0.8))
            }
            
            HStack(alignment: .firstTextBaseline) {
                Text(card.metricValue)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundColor(accentColor)
                Spacer()
            }
            
            Text(card.detailText)
                .font(.system(size: 11.5))
                .foregroundColor(Color.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            
            Divider().background(Color.white.opacity(0.1))
            
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color.liquidAmber)
                    .padding(.top, 1)
                Text(card.recommendation)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.textSecondary.opacity(0.92))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 18, glowColor: accentColor.opacity(0.25))
    }
    
    @ViewBuilder
    private var shapedIconBadge: some View {
        ZStack {
            switch card.shape {
            case .circle:
                Circle()
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(accentColor.opacity(0.75), lineWidth: 1.5))
            case .roundedSquare:
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 44, height: 44)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(accentColor.opacity(0.75), lineWidth: 1.5))
            case .diamond:
                DiamondShape()
                    .fill(accentColor.opacity(0.22))
                    .frame(width: 44, height: 44)
                    .overlay(DiamondShape().stroke(accentColor.opacity(0.8), lineWidth: 1.5))
            case .hexagon:
                HexagonShape()
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 44, height: 44)
                    .overlay(HexagonShape().stroke(accentColor.opacity(0.75), lineWidth: 1.5))
            case .capsule:
                Capsule()
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 48, height: 34)
                    .overlay(Capsule().strokeBorder(accentColor.opacity(0.75), lineWidth: 1.5))
            case .shield:
                ShieldShape()
                    .fill(accentColor.opacity(0.20))
                    .frame(width: 42, height: 44)
                    .overlay(ShieldShape().stroke(accentColor.opacity(0.75), lineWidth: 1.5))
            }
            
            Image(systemName: card.icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(accentColor)
                .shadow(color: accentColor.opacity(0.55), radius: 4)
        }
        .frame(width: 48, height: 46)
    }
}
