import SwiftUI

struct MindMapPane: View {
    @EnvironmentObject private var appState: AppState
    @State private var draftTitle = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("脑图")
                    .font(.headline)
                Spacer()
                Button {
                    if let id = appState.selectedDocumentID {
                        appState.ensureRootNode(documentID: id)
                    }
                } label: {
                    Image(systemName: "plus.circle")
                }
                .help("确保存在文档根节点")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            if appState.mindNodes.isEmpty {
                ContentUnavailableView(
                    "暂无脑图节点",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("创建标注后会自动生成节点；也可手动添加主题节点。")
                )
            } else {
                MindMapCanvas(
                    nodes: appState.mindNodes,
                    edges: appState.mindEdges,
                    onSelect: { appState.jumpToNode($0) },
                    onMove: { id, point in appState.moveNode(id: id, to: point) }
                )
            }

            Divider()

            HStack {
                TextField("新主题节点", text: $draftTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addNode)
                Button("添加") { addNode() }
                    .disabled(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(10)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func addNode() {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        appState.addLooseMindNode(title: title)
        draftTitle = ""
    }
}

struct MindMapCanvas: View {
    let nodes: [MindMapNodeItem]
    let edges: [MindMapEdgeItem]
    var onSelect: (MindMapNodeItem) -> Void
    var onMove: (String, CGPoint) -> Void

    @State private var dragOffsets: [String: CGSize] = [:]

    private var nodeMap: [String: MindMapNodeItem] {
        Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
    }

    var body: some View {
        GeometryReader { geo in
            let contentSize = canvasSize(in: geo.size)
            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    GridBackground()
                        .frame(width: contentSize.width, height: contentSize.height)

                    Canvas { context, _ in
                        for edge in edges {
                            guard let from = nodeMap[edge.fromNodeID],
                                  let to = nodeMap[edge.toNodeID] else { continue }
                            let fromPoint = displayPoint(for: from)
                            let toPoint = displayPoint(for: to)
                            var path = Path()
                            path.move(to: CGPoint(x: fromPoint.x + 70, y: fromPoint.y + 22))
                            path.addLine(to: CGPoint(x: toPoint.x + 70, y: toPoint.y + 22))
                            context.stroke(path, with: .color(.secondary.opacity(0.55)), lineWidth: 1.5)
                        }
                    }
                    .frame(width: contentSize.width, height: contentSize.height)
                    .allowsHitTesting(false)

                    ForEach(nodes) { node in
                        let point = displayPoint(for: node)
                        MindMapNodeView(node: node)
                            .position(x: point.x + 70, y: point.y + 22)
                            .gesture(
                                DragGesture()
                                    .onChanged { value in
                                        dragOffsets[node.id] = value.translation
                                    }
                                    .onEnded { value in
                                        let newPoint = CGPoint(
                                            x: node.posX + value.translation.width,
                                            y: node.posY + value.translation.height
                                        )
                                        dragOffsets[node.id] = .zero
                                        onMove(node.id, newPoint)
                                    }
                            )
                            .onTapGesture {
                                onSelect(node)
                            }
                    }
                }
                .frame(width: contentSize.width, height: contentSize.height)
            }
        }
    }

    private func displayPoint(for node: MindMapNodeItem) -> CGPoint {
        let offset = dragOffsets[node.id] ?? .zero
        return CGPoint(x: node.posX + offset.width, y: node.posY + offset.height)
    }

    private func canvasSize(in visible: CGSize) -> CGSize {
        let maxX = nodes.map(\.posX).max() ?? 0
        let maxY = nodes.map(\.posY).max() ?? 0
        return CGSize(
            width: max(visible.width, maxX + 260),
            height: max(visible.height, maxY + 180)
        )
    }
}

private struct MindMapNodeView: View {
    let node: MindMapNodeItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(node.title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            if node.noteID != nil {
                Text("跳转原文")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 140, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(node.noteID == nil ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
    }
}

private struct GridBackground: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 24
            var path = Path()
            stride(from: 0, through: size.width, by: step).forEach { x in
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            stride(from: 0, through: size.height, by: step).forEach { y in
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(.secondary.opacity(0.12)), lineWidth: 0.5)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }
}
