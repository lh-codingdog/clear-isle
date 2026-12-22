import IsleCore
import SwiftUI

// A weighted binary split preserves area, with a bounded view count even for
// directories containing hundreds of thousands of files.
struct SpaceMap: View {
    let model: Model
    let job: Job
    let rows: [Entry]
    @State private var focus: String?

    struct Tile: Identifiable {
        let item: Entry?
        let bytes: Int64
        let index: Int
        var id: String { item?.id ?? "other" }
        var name: String { item?.name ?? "其他项目" }
    }

    var tiles: [Tile] {
        // Scanner output is already largest first. Preserve that order through search.
        let sorted = rows.prefix { $0.bytes > 0 }
        let cutoff = 28
        var output = sorted.prefix(cutoff).enumerated().map { Tile(item: $1, bytes: $1.bytes, index: $0) }
        let rest = sorted.dropFirst(cutoff).reduce(Int64(0)) { $0 + $1.bytes }
        if rest > 0 { output.append(Tile(item: nil, bytes: rest, index: cutoff)) }
        return output
    }

    private let colors = [0x087E82, 0x217599, 0x466BB0, 0x537058, 0x91603D, 0x695894, 0x2B687A, 0x9C5257]

    var body: some View {
        let data = tiles
        let total = data.reduce(Int64(0)) { $0 + $1.bytes }
        VStack(alignment: .leading, spacing: 8) {
            if total == 0 {
                Blank(symbol: "square.grid.2x2", title: "当前项目未占用磁盘空间", detail: "切换到列表查看所有项目。")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let rects = partition(data[...], in: CGRect(origin: .zero, size: geo.size))
                    ZStack(alignment: .topLeading) {
                        ForEach(data) { tile in
                            let box = rects[tile.index]
                            if box.width > 4 && box.height > 4 {
                                cell(tile, box)
                                    .position(x: box.midX, y: box.midY)
                            }
                        }
                    }
                }
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    if let tile = data.first(where: { $0.id == focus }) {
                        Text(tile.item?.id.shortPath ?? "打开列表查看其他项目").lineLimit(1).truncationMode(.middle)
                        Spacer()
                        if let delta = job.changes[tile.id] {
                            Text((delta > 0 ? "+" : "−") + abs(delta).sizeText).foregroundStyle(Color.sea)
                        }
                        Text(
                            tile.bytes.sizeText
                                + String(format: " · %.1f%%", 100 * Double(tile.bytes) / Double(total))
                        )
                        .fixedSize()
                    } else {
                        Text("面积表示占比，点击进入文件夹或在访达中显示文件。完整内容见列表。")
                    }
                }.font(.caption).foregroundStyle(Color.sub).frame(height: 19)
            }
        }.padding(10)
    }

    func cell(_ tile: Tile, _ box: CGRect) -> some View {
        let w = box.width - 3
        let h = box.height - 3
        let active = focus == tile.id
        return Button {
            if let item = tile.item { model.explore(item, in: job) } else { job.analysisView = .list }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                if w > 52 && h > 22 {
                    if w > 100 && h > 88 {
                        Image(
                            systemName: tile.item == nil
                                ? "ellipsis" : tile.item?.category == .folder ? "folder.fill" : "doc.fill"
                        ).opacity(0.8)
                    }
                    Text(tile.name).font(.system(size: w > 135 && h > 75 ? 15 : 12, weight: .semibold))
                        .lineLimit(1).truncationMode(.middle)
                    if h > 51 && w > 69 {
                        Text((tile.item?.complete == false ? "≥ " : "") + tile.bytes.sizeText)
                            .font(.system(size: 12, weight: .medium, design: .rounded)).lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(w > 110 && h > 62 ? 12 : 4)
            .frame(width: w, height: h, alignment: .leading)
            .background(Color(hex: tile.item == nil ? 0x556779 : colors[tile.index % colors.count]))
            .brightness(active ? 0.07 : 0)
            .clipShape(RoundedRectangle(cornerRadius: min(9, w / 5, h / 5)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(tile.name + " · " + tile.bytes.sizeText)
        .accessibilityLabel(tile.name + " " + tile.bytes.sizeText)
        .onHover { inside in
            if inside { focus = tile.id } else if active { focus = nil }
        }
    }

    func partition(_ data: ArraySlice<Tile>, in rect: CGRect) -> [CGRect] {
        guard data.count > 1 else { return data.isEmpty ? [] : [rect] }
        let total = data.reduce(0.0) { $0 + Double($1.bytes) }
        var first = 0.0
        var index = data.startIndex
        for tile in data.dropLast() {
            let next = first + Double(tile.bytes)
            if first > 0 && abs(next - total / 2) >= abs(first - total / 2) { break }
            first = next
            index += 1
        }
        let wide = rect.width > rect.height
        let length = (wide ? rect.width : rect.height) * first / total
        let (a, b) = rect.divided(atDistance: length, from: wide ? .minXEdge : .minYEdge)
        return partition(data[..<index], in: a) + partition(data[index...], in: b)
    }
}
