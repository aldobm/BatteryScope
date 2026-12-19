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
    @State private var hoveredSample: ThermalHistorySample? = nil
    @State private var selectedSampleId: UUID? = nil
    
    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // 1. Hero Thermal Summary Card
            heroBanner
            
            // 2. Historical Temperature Bar Chart (Right below Hero Banner)
            tempHistoryChartSection
            
            // 3. Grid of Diagnostic Cards (Icon + Color + Distinct Shape)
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
                    Label(formatTemp(service.virtualTempC > 0 ? service.virtualTempC : service.batteryTempC), systemImage: "thermometer.medium")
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
    
    private var tempHistoryChartSection: some View {
        let samples = Array(service.tempHistory.reversed())
        let activeSample: ThermalHistorySample? = hoveredSample
            ?? samples.first(where: { $0.id == selectedSampleId })
            ?? samples.first
        
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.xaxis")
                        .foregroundColor(Color.liquidCyan)
                        .font(.system(size: 14, weight: .bold))
                    Text("\(loc("thermal_history_title")) (\(tempUnitSymbol()))")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                if let s = activeSample {
                    HStack(spacing: 10) {
                        Image(systemName: s.isCharging ? "bolt.fill" : "battery.100")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(s.isCharging ? Color.liquidAmber : Color.liquidCyan)
                        
                        Text(s.shortTime)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        
                        Text(formatTemp(s.tempC))
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundColor(barColor(for: s.tempC))
                        
                        Text(String(format: "%.0f%% CPU", s.cpuNormalizedPercent))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(Color.liquidAmber)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Capsule())
                }
            }
            
            if samples.isEmpty {
                Text(loc("thermal_history_empty"))
                    .font(.system(size: 12))
                    .foregroundColor(Color.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .center)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(samples) { sample in
                                let barCol = barColor(for: sample.tempC)
                                let isHighlighted = activeSample?.id == sample.id
                                let normalizedH = max(18.0, min(92.0, ((sample.tempC - 20.0) / 35.0) * 92.0))
                                
                                Button(action: {
                                    withAnimation(.spring(response: 0.2)) {
                                        selectedSampleId = sample.id
                                    }
                                }) {
                                    VStack(spacing: 4) {
                                        HStack(spacing: 2) {
                                            if sample.isCharging {
                                                Image(systemName: "bolt.fill")
                                                    .font(.system(size: 7.5, weight: .bold))
                                                    .foregroundColor(Color.liquidAmber)
                                            }
                                            Text(formatTempShort(sample.tempC))
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .foregroundColor(isHighlighted ? .white : barCol.opacity(0.95))
                                        }
                                        
                                        ZStack(alignment: .bottom) {
                                            // Background full-height track
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(Color.white.opacity(0.05))
                                                .frame(width: 32, height: 96)
                                            
                                            // Colored temperature bar
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(
                                                    LinearGradient(
                                                        colors: [barCol, barCol.opacity(0.45)],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .frame(width: 32, height: normalizedH)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .strokeBorder(isHighlighted ? Color.white.opacity(0.9) : Color.white.opacity(0.14), lineWidth: isHighlighted ? 1.6 : 0.6)
                                                )
                                                .shadow(color: isHighlighted ? barCol.opacity(0.65) : .clear, radius: 5)
                                        }
                                        
                                        Text(sample.shortTime)
                                            .font(.system(size: 9, weight: isHighlighted ? .bold : .medium, design: .monospaced))
                                            .foregroundColor(isHighlighted ? Color.liquidCyan : Color.textMuted)
                                    }
                                }
                                .buttonStyle(.plain)
                                .id(sample.id)
                                .onHover { hovering in
                                    withAnimation(.easeInOut(duration: 0.12)) {
                                        hoveredSample = hovering ? sample : nil
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.top, 4)
                        .frame(minHeight: 136, alignment: .bottom)
                    }
                    .onAppear {
                        if let firstId = samples.first?.id {
                            proxy.scrollTo(firstId, anchor: .leading)
                        }
                    }
                }
            }
            
            // Rich Detail Strip for Selected / Hovered Bar
            if let s = activeSample {
                HStack(spacing: 14) {
                    detailMetric(icon: "thermometer.medium", color: barColor(for: s.tempC), label: loc("thermal_bar_pkg"), value: formatTemp(s.tempC))
                    Divider().frame(height: 22).background(Color.white.opacity(0.12))
                    detailMetric(icon: "battery.100", color: Color.liquidCyan, label: loc("thermal_bar_batt"), value: formatTemp(s.batteryTempC))
                    Divider().frame(height: 22).background(Color.white.opacity(0.12))
                    detailMetric(icon: "cpu", color: Color.liquidAmber, label: "CPU", value: String(format: "%.0f%%", s.cpuNormalizedPercent))
                    Divider().frame(height: 22).background(Color.white.opacity(0.12))
                    detailMetric(icon: s.isCharging ? "bolt.fill" : "flame.fill", color: s.isCharging ? Color.liquidAmber : Color.liquidPink, label: loc("thermal_bar_power"), value: String(format: "%.1f W", s.powerWatts))
                    Divider().frame(height: 22).background(Color.white.opacity(0.12))
                    detailMetric(icon: "app.badge.fill", color: Color(hex: "3A86FF"), label: loc("thermal_bar_top"), value: s.topProcessName)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(hex: "0A0414").opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
            }
            
            // Legend
            HStack(spacing: 14) {
                legendDot(color: Color.liquidCyan, label: "< \(formatTemp(35, decimals: 0)) (\(loc("thermal_sev_optimal")))")
                legendDot(color: Color(hex: "3A86FF"), label: "\(formatTempValue(35, decimals: 0))–\(formatTemp(38, decimals: 0)) (\(loc("thermal_sev_moderate")))")
                legendDot(color: Color.liquidAmber, label: "\(formatTempValue(38, decimals: 0))–\(formatTemp(42, decimals: 0)) (\(loc("thermal_sev_high")))")
                legendDot(color: Color.liquidPink, label: "≥ \(formatTemp(42, decimals: 0)) (\(loc("thermal_sev_critical")))")
                Spacer()
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 18)
    }
    
    private func detailMetric(icon: String, color: Color, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(Color.textMuted)
                Text(value)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
        }
    }
    
    private func barColor(for tempC: Double) -> Color {
        if tempC >= 42.0 { return Color.liquidPink }
        if tempC >= 38.0 { return Color.liquidAmber }
        if tempC >= 35.0 { return Color(hex: "3A86FF") }
        return Color.liquidCyan
    }
    
    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Color.textSecondary)
        }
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
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(card.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(Color.textMuted)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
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
