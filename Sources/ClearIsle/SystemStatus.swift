import Charts
import Darwin
import SwiftUI

private struct ProcessorTicks {
    let busy: UInt64
    let idle: UInt64

    static func read() -> ProcessorTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return Self(busy: UInt64(ticks.0) + UInt64(ticks.1) + UInt64(ticks.3), idle: UInt64(ticks.2))
    }

    func fraction(since old: Self?) -> Double? {
        guard let old, busy >= old.busy, idle >= old.idle else { return nil }
        let active = busy - old.busy
        let elapsed = active + (idle - old.idle)
        return elapsed > 0 ? Double(active) / Double(elapsed) : nil
    }
}

private func activeMemory() -> Int64? {
    var vm = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    let status = withUnsafeMutablePointer(to: &vm) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(host, HOST_VM_INFO64, $0, &count)
        }
    }
    guard status == KERN_SUCCESS else { return nil }
    let pages = Int64(vm.active_count) + Int64(vm.wire_count) + Int64(vm.compressor_page_count)
    return pages * Int64(getpagesize())
}

struct SystemStatus: View {
    let model: Model
    @Environment(\.scenePhase) var phase
    @State private var cpu: [Double] = []
    @State private var memory: [Double] = []
    @State private var temperature = "—"
    @State private var uptime = "—"
    private var paused: Bool { model.statusPaused }
    @State private var memoryUsed: Int64?
    let capacity = Int64(ProcessInfo.processInfo.physicalMemory)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Heading(title: "运行状态")
                Spacer()
                Text(IslandWindow.platform).foregroundStyle(Color.sub)
                Button {
                    model.statusPaused.toggle()
                } label: {
                    Label(paused ? "继续" : "暂停", systemImage: paused ? "play.fill" : "pause.fill")
                }.buttonStyle(ActionStyle())
            }
            HStack(spacing: 10) {
                graph(
                    "CPU 使用率", "cpu", .sea, cpu,
                    cpu.last.map { String(format: "%.1f%%", $0 * 100) } ?? "—",
                    "\(ProcessInfo.processInfo.activeProcessorCount) 个逻辑核心")
                graph(
                    "内存占用估算", "memorychip", .indigo, memory, memoryUsed?.sizeText ?? "—",
                    "活跃、固定及压缩内存 · 共 " + capacity.sizeText)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(model.volume.name, systemImage: "internaldrive").font(.headline)
                    Spacer()
                    Text("可用 " + model.volume.free.sizeText + " / " + model.volume.total.sizeText)
                        .monospacedDigit()
                }
                ProgressView(value: model.volume.fraction).tint(Color.sea)
                HStack {
                    Label("已运行 " + uptime, systemImage: "clock")
                    Spacer()
                    Label("散热状态 · " + temperature, systemImage: "thermometer.medium")
                }.foregroundStyle(Color.sub)
            }.padding(14).surface()
            Text(paused ? "已暂停采样" : "每秒采样一次，显示最近 60 个样本。离开此页后停止采样。")
                .font(.callout).foregroundStyle(Color.sub)
        }.padding(19)
            .task(id: phase == .active && !paused) {
                guard phase == .active && !paused else { return }
                var last = ProcessorTicks.read()
                var tick = 0
                while !Task.isCancelled {
                    let now = ProcessorTicks.read()
                    if let value = now?.fraction(since: last) {
                        cpu = Array(cpu.suffix(59)) + [value]
                    }
                    last = now
                    memoryUsed = activeMemory()
                    if let memoryUsed {
                        memory = Array(memory.suffix(59)) + [min(1, Double(memoryUsed) / Double(capacity))]
                    }
                    let info = ProcessInfo.processInfo
                    temperature =
                        switch info.thermalState {
                        case .nominal: "正常"
                        case .fair: "略高"
                        case .serious: "较高"
                        case .critical: "过热"
                        @unknown default: "未知"
                        }
                    let minutes = Int(info.systemUptime) / 60
                    uptime = "\(minutes / 60) 小时 \(minutes % 60) 分钟"
                    if tick % 5 == 0 { model.volume = Volume() }
                    tick += 1
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
            }
    }

    func graph(
        _ title: String, _ symbol: String, _ tint: Color, _ samples: [Double],
        _ value: String, _ detail: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(tint)
            Text(value).font(.system(size: 29, weight: .bold, design: .rounded)).monospacedDigit()
            Text(detail).font(.caption).foregroundStyle(Color.sub)
            Chart(Array(samples.enumerated()), id: \.offset) { index, sample in
                let x = 60 - samples.count + index
                AreaMark(x: .value("样本", x), y: .value("占比", sample))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [tint.opacity(0.27), tint.opacity(0.02)],
                            startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("样本", x), y: .value("占比", sample)).foregroundStyle(tint)
            }
            .chartXScale(domain: 0...59).chartYScale(domain: 0...1)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(values: [0.0, 0.5, 1.0]) {
                    AxisGridLine()
                    AxisValueLabel(
                        format: FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0)))
                }
            }
            .frame(minHeight: 62)
        }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity).surface()
    }
}
