import IsleCore
import SwiftUI

struct Confirmation: View {
    let model: Model
    let plan: Plan
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text("确认移入废纸篓？").font(.title2.bold())
            Text("\(plan.entries.count) 项，共 \(plan.entries.reduce(Int64(0)) { $0+$1.bytes }.sizeText)。清空废纸篓后才会释放空间。")
                .foregroundStyle(Color.sub)
            if plan.entries.contains(where: { [.developer, .build].contains($0.category) }) {
                Text("下次构建可能需要重新下载依赖。请先停止相关构建任务。").foregroundStyle(Color.orange)
            }
            if plan.entries.contains(where: { $0.individualOnly && $0.category != .app }) {
                Text("含需单独确认的缓存或压缩包。请核对路径，确保不再需要。").foregroundStyle(Color.orange)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(plan.entries) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.name).font(.headline).lineLimit(1).truncationMode(.middle)
                                Text(entry.id.shortPath).font(.caption).lineLimit(2)
                                    .truncationMode(.middle).foregroundStyle(Color.sub)
                            }.revealable(entry.url)
                            Spacer()
                            Text(entry.bytes.sizeText).monospacedDigit()
                            GlyphButton(symbol: "magnifyingglass", label: "在访达中显示") { reveal(entry.url) }
                        }.padding(12)
                        Divider()
                    }
                }
            }.surface(12)
            if model.moving {
                ProgressView(
                    "正在复查并移入废纸篓  \(model.movedCount) / \(plan.entries.count)",
                    value: Double(model.movedCount), total: Double(plan.entries.count))
            } else {
                HStack {
                    Button("取消") { model.confirmation = nil }.buttonStyle(ActionStyle()).keyboardShortcut(
                        .cancelAction)
                    Spacer()
                    Button {
                        model.perform(plan)
                    } label: {
                        Label("移入废纸篓", systemImage: "trash")
                    }
                    .buttonStyle(ActionStyle(primary: true, danger: true))
                }
            }
        }.padding(26).frame(width: 545, height: 440).background(Color.canvas)
    }
}

struct ReceiptView: View {
    let model: Model
    let receipt: Receipt
    @State private var restoreError: String?
    @Environment(\.dismiss) var dismiss
    var current: Receipt { model.history.first { $0.id == receipt.id } ?? receipt }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(receipt.tool.rawValue).font(.title2.bold())
            Text(receipt.date.formatted(date: .abbreviated, time: .standard)).font(.callout).foregroundStyle(
                Color.sub)
            Text(
                "移入废纸篓 \(receipt.moved) 项，共 \(receipt.bytes.sizeText)   ·   跳过 \(receipt.outcomes.count - receipt.moved) 项"
            )
            .font(.headline)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(current.outcomes) { result in
                        HStack {
                            Image(systemName: result.succeeded ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .foregroundStyle(result.succeeded ? Color.sea : Color.orange)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(result.path.shortPath).lineLimit(2).truncationMode(.middle).help(result.path)
                                    .textSelection(.enabled)
                                if let error = result.error { Text(error).font(.caption).foregroundStyle(Color.sub) }
                            }
                            Spacer()
                            Text(result.bytes.sizeText).font(.caption)
                            if result.restoredAt != nil {
                                Text("已放回").font(.caption).foregroundStyle(Color.sea)
                            } else if result.canRestore {
                                Button("放回") {
                                    do { try model.restore(result, in: receipt.id) } catch {
                                        restoreError = error.localizedDescription
                                    }
                                }.buttonStyle(ActionStyle()).help("放回原处，不覆盖同名文件")
                            }
                        }.padding(13)
                        Divider()
                    }
                }
            }.surface()
            Text("放回前会核对原位置。同名文件会保留，无法自动放回时可打开废纸篓。").foregroundStyle(Color.sub)
            HStack {
                Button("打开废纸篓") { model.showTrash() }.buttonStyle(ActionStyle())
                Spacer()
                Button("完成") { dismiss() }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 575, height: 460).background(Color.canvas)
            .alert("无法放回", isPresented: Binding(get: { restoreError != nil }, set: { if !$0 { restoreError = nil } }))
        {
            Button("好") { restoreError = nil }
        } message: {
            Text(restoreError ?? "")
        }
    }
}

struct HistoryView: View {
    let model: Model
    @State private var clearing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Heading(title: "清理记录")
                Spacer()
                if !model.history.isEmpty {
                    Button("清空记录") { clearing = true }.buttonStyle(ActionStyle())
                }
                Button("打开废纸篓") { model.showTrash() }.buttonStyle(ActionStyle())
            }
            if model.history.isEmpty {
                Blank(symbol: "clock.arrow.circlepath", title: "暂无清理记录", detail: "完成清理后，最近 30 次操作会保存在这台 Mac 上。")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("最近 30 次操作仅保存在本机。移入废纸篓的文件仍会占用磁盘空间。").foregroundStyle(Color.sub)
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.history) { record in
                            Button {
                                model.receipt = record
                            } label: {
                                HStack(spacing: 15) {
                                    Image(systemName: Page.tool(record.tool).symbol).foregroundStyle(Color.sea)
                                        .font(.title2).frame(width: 44, height: 44).background(
                                            Color.foam, in: RoundedRectangle(cornerRadius: 11))
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(record.tool.rawValue).font(.headline)
                                        Text(record.date.formatted(date: .abbreviated, time: .standard))
                                            .foregroundStyle(Color.sub)
                                    }
                                    Spacer()
                                    Text("已移动 \(record.moved) 项  ·  跳过 \(record.outcomes.count - record.moved) 项")
                                        .foregroundStyle(Color.sub)
                                    Text(record.bytes.sizeText).font(.headline).monospacedDigit()
                                    Image(systemName: "chevron.right").foregroundStyle(Color.faint)
                                }.padding(16).surface()
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }.padding(21)
            .alert("清空所有清理记录？", isPresented: $clearing) {
                Button("取消", role: .cancel) {}
                Button("清空记录", role: .destructive) {
                    model.history = []
                    model.saveHistory()
                }
            } message: {
                Text("废纸篓中的文件会保留，清空记录后需在访达中手动恢复。")
            }
    }
}

struct Preferences: View {
    @Bindable var model: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Heading(title: "设置")
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 16) {
                        HStack {
                            Text("外观").font(.headline)
                            Spacer()
                            Picker("外观", selection: $model.appearance) {
                                Text("跟随系统").tag(0)
                                Text("浅色").tag(1)
                                Text("深色").tag(2)
                            }.pickerStyle(.segmented).labelsHidden().frame(width: 235)
                        }
                        Divider()
                        HStack {
                            Text("保留近期日志").font(.headline)
                            Spacer()
                            Picker("保留天数", selection: $model.logDays) {
                                ForEach([7, 14, 30, 90], id: \.self) { Text("\($0) 天").tag($0) }
                            }.frame(width: 110).labelsHidden()
                        }
                        Divider()
                        Toggle("智能清理时预选过期日志", isOn: $model.selectLogs).toggleStyle(.switch).font(.headline)
                    }.padding(19).surface()
                    Text("忽略列表").font(.system(size: 16, weight: .semibold))
                    VStack(alignment: .leading, spacing: 12) {
                        if model.ignored.isEmpty {
                            Text("在扫描结果的「…」菜单中选择「始终忽略此路径」，后续扫描将跳过该项目。")
                                .foregroundStyle(Color.sub)
                        } else {
                            ForEach(model.ignored.sorted(), id: \.self) { path in
                                HStack {
                                    Text(path.shortPath).lineLimit(1).truncationMode(.middle).help(path)
                                    Spacer()
                                    Button("恢复扫描") { model.ignore(path, adding: false) }.buttonStyle(ActionStyle())
                                }
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(19).surface()
                    HStack(spacing: 13) {
                        Image(nsImage: Art.icon).resizable().frame(width: 53, height: 53)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(
                                "清屿  "
                                    + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                                        as? String ?? "开发版")
                            ).font(.headline)
                            Text("本地扫描，手动确认。清理项目只会移入废纸篓。").foregroundStyle(Color.sub)
                        }
                        Spacer()
                        Link("Mole 开源项目", destination: URL(string: "https://github.com/tw93/Mole")!)
                        Button("GPL v3") {
                            if let path = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
                                NSWorkspace.shared.open(path)
                            } else {
                                NSWorkspace.shared.open(URL(filePath: "LICENSE"))
                            }
                        }.buttonStyle(.link)
                    }.padding(15).surface()
                }.padding(2)
            }
        }.padding(21)
    }
}
