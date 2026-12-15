import IsleCore
import SwiftUI

struct SmartSummary: View {
    @Bindable var job: Job
    let report: Report

    var body: some View {
        HStack(spacing: 10) {
            tile(
                .available, symbol: "checkmark.circle.fill", color: .sea,
                entries: report.entries.filter { $0.canSelect && !$0.individualOnly })
            tile(
                .review, symbol: "eye.fill", color: Color(day: 0xAD7106, night: 0xFFC464),
                entries: report.entries.filter { $0.canSelect && $0.individualOnly })
            tile(
                .locked, symbol: "lock.fill", color: .sub,
                entries: report.entries.filter { !$0.canSelect })
        }
    }

    func tile(_ scope: Scope, symbol: String, color: Color, entries: [Entry]) -> some View {
        let active = job.scope == scope
        let bytes = entries.reduce(Int64(0)) { $0 + $1.bytes }
        return Button {
            job.show(scope)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(color)
                    .frame(width: 32, height: 32).background(color.opacity(0.1), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(scope.rawValue + " · " + String(entries.count)).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.sub)
                    Text(bytes.sizeText).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(
                        Color.ink)
                }
                Spacer(minLength: 0)
                if active || !entries.isEmpty {
                    Image(systemName: active ? "xmark.circle.fill" : "chevron.right")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(active ? color : .faint)
                }
            }.padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 74).contentShape(Rectangle())
                .surface(15, fill: active ? color.opacity(0.06) : .panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(
                        active ? color.opacity(0.6) : .clear))
        }.buttonStyle(.plain).disabled(entries.isEmpty && !active)
            .help(active ? "返回全部结果" : "只查看" + scope.rawValue + "的项目")
    }
}

struct ScanNotes: View {
    let report: Report
    @State private var showing = false
    var body: some View {
        Button {
            showing.toggle()
        } label: {
            HStack(spacing: 4) {
                Text("\(report.skipped) 项未完整读取")
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
            }.font(.system(size: 12)).foregroundStyle(Color.sea)
        }.buttonStyle(.plain).help("查看跳过的原因").popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 12) {
                Text("扫描说明").font(.headline)
                Text("无法确认的项目会保留。这里最多展示 24 条，详情不会写入清理记录。")
                    .font(.callout).foregroundStyle(Color.sub).fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(report.notes.enumerated()), id: \.offset) { _, note in
                            Divider()
                            Text(note.reason).font(.system(size: 13, weight: .medium))
                            Text(note.path.shortPath).font(.caption).foregroundStyle(Color.sub)
                                .lineLimit(2).truncationMode(.middle).help(note.path).textSelection(.enabled)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: min(310, CGFloat(report.notes.count) * 81))
            }.padding(18).frame(width: 355)
        }
    }
}
