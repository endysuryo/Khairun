import SwiftUI

struct GroupGraphCanvasView: View {
    let group: ProjectGroup
    let projects: [Project]
    @Binding var selectedConnectionID: UUID?
    @Binding var selectedNodeID: UUID?
    let zoomScale: CGFloat
    let onSelectProject: (UUID) -> Void

    @EnvironmentObject private var groupStore: GroupStore
    @EnvironmentObject private var processManager: ProcessManager
    @Environment(\.colorScheme) private var colorScheme

    private let nodeWidth: CGFloat = 220
    private let nodeHeight: CGFloat = 94
    private let portRadius: CGFloat = 6
    private let canvasPadding: CGFloat = 80

    @State private var draggingNodeID: UUID?
    @State private var draggingNodeOffset: CGSize = .zero

    @State private var connectingFromProjectID: UUID?
    @State private var connectingCurrentPoint: CGPoint = .zero
    @State private var hoveredTargetProjectID: UUID?

    private var autoPositions: [String: GroupNodePosition] {
        group.autoLayoutPositions(
            nodeWidth: Double(nodeWidth),
            nodeHeight: Double(nodeHeight)
        )
    }

    private var waveIndexByProjectID: [UUID: Int] {
        var map: [UUID: Int] = [:]
        for (waveIdx, level) in group.executionLevels().enumerated() {
            for id in level {
                map[id] = waveIdx
            }
        }
        return map
    }

    private var validConnections: [GroupConnection] {
        group.validConnections()
    }

    private var canvasSize: CGSize {
        var maxX: CGFloat = 760
        var maxY: CGFloat = 460

        for project in projects {
            let origin = effectiveOrigin(for: project.id)
            maxX = max(maxX, origin.x + nodeWidth + canvasPadding)
            maxY = max(maxY, origin.y + nodeHeight + canvasPadding)
        }

        if connectingFromProjectID != nil {
            maxX = max(maxX, connectingCurrentPoint.x + canvasPadding)
            maxY = max(maxY, connectingCurrentPoint.y + canvasPadding)
        }

        return CGSize(width: maxX, height: maxY)
    }

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    drawDotGrid(in: &context, size: size)
                    drawConnections(in: &context)
                    drawDraftConnection(in: &context)
                }
                .frame(width: canvasSize.width, height: canvasSize.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("groupGraphCanvas"))
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            if hypot(dx, dy) < 6 {
                                handleBackgroundTap(at: value.location)
                            }
                        }
                )

                ForEach(projects) { project in
                    let origin = effectiveOrigin(for: project.id)
                    let isTargetHovered = hoveredTargetProjectID == project.id
                    let targetValid = isTargetHovered && isValidDropTarget(project.id)

                    let connectableTargets = projects.filter { target in
                        target.id != project.id && group.canAddConnection(from: project.id, to: target.id)
                    }
                    let outgoingConnections = validConnections.filter { $0.fromProjectID == project.id }

                    GroupGraphNodeView(
                        project: project,
                        session: processManager.session(for: project),
                        metrics: processManager.metrics(for: project.id),
                        waveIndex: waveIndexByProjectID[project.id] ?? 0,
                        isSelected: selectedNodeID == project.id,
                        isConnectingSource: connectingFromProjectID == project.id,
                        hoverState: isTargetHovered ? (targetValid ? .validTarget : .invalidTarget) : .none,
                        nodeWidth: nodeWidth,
                        nodeHeight: nodeHeight,
                        portRadius: portRadius,
                        connectableTargets: connectableTargets,
                        outgoingConnections: outgoingConnections,
                        projectNamesByID: Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.name) }),
                        onTapSelect: {
                            selectedNodeID = project.id
                            selectedConnectionID = nil
                        },
                        onDoubleTapOpen: {
                            onSelectProject(project.id)
                        },
                        onConnectTo: { targetID in
                            _ = groupStore.addConnection(groupID: group.id, from: project.id, to: targetID)
                        },
                        onDisconnect: { connectionID in
                            groupStore.removeConnection(groupID: group.id, connectionID: connectionID)
                        },
                        outputPortDragGesture: outputPortGesture(for: project.id)
                    )
                    .position(x: origin.x + nodeWidth / 2, y: origin.y + nodeHeight / 2)
                    .gesture(nodeDragGesture(for: project.id))
                    .zIndex(draggingNodeID == project.id ? 10 : 1)
                }

                if let selectedID = selectedConnectionID,
                   let conn = validConnections.first(where: { $0.id == selectedID }) {
                    let start = outputPortPoint(for: conn.fromProjectID)
                    let end = inputPortPoint(for: conn.toProjectID)
                    let mid = bezierMidpoint(from: start, to: end)

                    Button {
                        groupStore.removeConnection(groupID: group.id, connectionID: conn.id)
                        selectedConnectionID = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.red)
                            .background(
                                Circle()
                                    .fill(Color(nsColor: .windowBackgroundColor))
                                    .padding(2)
                            )
                    }
                    .buttonStyle(.plain)
                    .position(mid)
                    .help("Delete selected link")
                    .accessibilityLabel("Delete selected connector")
                    .zIndex(20)
                }
            }
            .coordinateSpace(name: "groupGraphCanvas")
        .onAppear {
            processManager.beginMetricsObservation()
        }
        .onDisappear {
            processManager.endMetricsObservation()
        }
            .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
            .scaleEffect(zoomScale, anchor: .topLeading)
            .frame(
                width: canvasSize.width * zoomScale,
                height: canvasSize.height * zoomScale,
                alignment: .topLeading
            )
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dependency graph canvas, \(projects.count) \(projects.count == 1 ? "project" : "projects"), \(validConnections.count) \(validConnections.count == 1 ? "link" : "links")")
    }

    // MARK: - Coordinate & Geometry Helpers

    private func baseOrigin(for projectID: UUID) -> CGPoint {
        if let saved = group.position(for: projectID) {
            return CGPoint(x: saved.x, y: saved.y)
        }
        if let fallback = autoPositions[projectID.uuidString] {
            return CGPoint(x: fallback.x, y: fallback.y)
        }
        return CGPoint(x: 56, y: 56)
    }

    private func effectiveOrigin(for projectID: UUID) -> CGPoint {
        let base = baseOrigin(for: projectID)
        guard draggingNodeID == projectID else { return base }
        return CGPoint(
            x: max(24, base.x + draggingNodeOffset.width),
            y: max(24, base.y + draggingNodeOffset.height)
        )
    }

    private func inputPortPoint(for projectID: UUID) -> CGPoint {
        let origin = effectiveOrigin(for: projectID)
        return CGPoint(x: origin.x, y: origin.y + nodeHeight / 2)
    }

    private func outputPortPoint(for projectID: UUID) -> CGPoint {
        let origin = effectiveOrigin(for: projectID)
        return CGPoint(x: origin.x + nodeWidth, y: origin.y + nodeHeight / 2)
    }

    private func controlPoints(from start: CGPoint, to end: CGPoint) -> (CGPoint, CGPoint) {
        let dx = abs(end.x - start.x)
        let offset = max(48, dx * 0.45)
        let cp1 = CGPoint(x: start.x + offset, y: start.y)
        let cp2 = CGPoint(x: end.x - offset, y: end.y)
        return (cp1, cp2)
    }

    private func bezierPath(from start: CGPoint, to end: CGPoint) -> Path {
        let (cp1, cp2) = controlPoints(from: start, to: end)
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: cp1, control2: cp2)
        return path
    }

    private func bezierPoint(t: CGFloat, from p0: CGPoint, to p3: CGPoint) -> CGPoint {
        let (p1, p2) = controlPoints(from: p0, to: p3)
        let u = 1 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t

        let x = uuu * p0.x + 3 * uu * t * p1.x + 3 * u * tt * p2.x + ttt * p3.x
        let y = uuu * p0.y + 3 * uu * t * p1.y + 3 * u * tt * p2.y + ttt * p3.y
        return CGPoint(x: x, y: y)
    }

    private func bezierMidpoint(from start: CGPoint, to end: CGPoint) -> CGPoint {
        bezierPoint(t: 0.5, from: start, to: end)
    }

    private func arrowHeadPath(from start: CGPoint, to end: CGPoint, length: CGFloat = 9, angle: CGFloat = .pi / 6) -> Path {
        let (_, cp2) = controlPoints(from: start, to: end)
        var dx = end.x - cp2.x
        var dy = end.y - cp2.y
        if hypot(dx, dy) < 0.001 {
            dx = end.x - start.x
            dy = end.y - start.y
        }
        let theta = atan2(dy, dx)

        let p1 = CGPoint(
            x: end.x - length * cos(theta - angle),
            y: end.y - length * sin(theta - angle)
        )
        let p2 = CGPoint(
            x: end.x - length * cos(theta + angle),
            y: end.y - length * sin(theta + angle)
        )

        var path = Path()
        path.move(to: end)
        path.addLine(to: p1)
        path.move(to: end)
        path.addLine(to: p2)
        return path
    }

    // MARK: - Canvas Drawing

    private func drawDotGrid(in context: inout GraphicsContext, size: CGSize) {
        let step: CGFloat = 24
        let dotColor = colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.08)

        var x: CGFloat = step
        while x < size.width {
            var y: CGFloat = step
            while y < size.height {
                let rect = CGRect(x: x - 1, y: y - 1, width: 2, height: 2)
                context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                y += step
            }
            x += step
        }
    }

    private func drawConnections(in context: inout GraphicsContext) {
        let projectMap = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })

        for conn in validConnections {
            let start = outputPortPoint(for: conn.fromProjectID)
            let end = inputPortPoint(for: conn.toProjectID)
            let path = bezierPath(from: start, to: end)
            let arrow = arrowHeadPath(from: start, to: end)

            let isSelected = selectedConnectionID == conn.id
            let isSourceRunning: Bool = {
                guard let source = projectMap[conn.fromProjectID] else { return false }
                return processManager.session(for: source).state == .running
            }()

            let strokeColor: Color
            let lineWidth: CGFloat
            if isSelected {
                strokeColor = .accentColor
                lineWidth = 2.8
            } else if isSourceRunning {
                strokeColor = .green.opacity(0.85)
                lineWidth = 2.2
            } else {
                strokeColor = .secondary.opacity(0.65)
                lineWidth = 1.8
            }

            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            context.stroke(path, with: .color(strokeColor), style: style)
            context.stroke(arrow, with: .color(strokeColor), style: style)
        }
    }

    private func drawDraftConnection(in context: inout GraphicsContext) {
        guard let sourceID = connectingFromProjectID else { return }
        let start = outputPortPoint(for: sourceID)
        let end: CGPoint
        if let targetID = hoveredTargetProjectID {
            end = inputPortPoint(for: targetID)
        } else {
            end = connectingCurrentPoint
        }

        let color: Color
        if let targetID = hoveredTargetProjectID {
            color = isValidDropTarget(targetID) ? .green : .red
        } else {
            color = .accentColor
        }

        let path = bezierPath(from: start, to: end)
        let arrow = arrowHeadPath(from: start, to: end)

        context.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [6, 4])
        )
        context.stroke(
            arrow,
            with: .color(color),
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
        )
    }

    // MARK: - Gestures

    private func nodeDragGesture(for projectID: UUID) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("groupGraphCanvas"))
            .onChanged { value in
                if draggingNodeID != projectID {
                    draggingNodeID = projectID
                    selectedNodeID = projectID
                    selectedConnectionID = nil
                }
                draggingNodeOffset = value.translation
            }
            .onEnded { value in
                let base = baseOrigin(for: projectID)
                let finalX = max(24.0, Double(base.x + value.translation.width))
                let finalY = max(24.0, Double(base.y + value.translation.height))
                draggingNodeID = nil
                draggingNodeOffset = .zero
                groupStore.updateNodePosition(
                    groupID: group.id,
                    projectID: projectID,
                    position: GroupNodePosition(x: finalX, y: finalY)
                )
            }
    }

    private func outputPortGesture(for sourceID: UUID) -> AnyGesture<DragGesture.Value> {
        let gesture = DragGesture(minimumDistance: 2, coordinateSpace: .named("groupGraphCanvas"))
            .onChanged { value in
                connectingFromProjectID = sourceID
                connectingCurrentPoint = value.location
                hoveredTargetProjectID = hitTestNode(at: value.location, excluding: sourceID)
            }
            .onEnded { value in
                let targetID = hitTestNode(at: value.location, excluding: sourceID)
                if let targetID {
                    _ = groupStore.addConnection(groupID: group.id, from: sourceID, to: targetID)
                }
                connectingFromProjectID = nil
                hoveredTargetProjectID = nil
                connectingCurrentPoint = .zero
            }
        return AnyGesture(gesture)
    }

    private func hitTestNode(at point: CGPoint, excluding excludedID: UUID) -> UUID? {
        for project in projects where project.id != excludedID {
            let origin = effectiveOrigin(for: project.id)
            let hitRect = CGRect(
                x: origin.x - 16,
                y: origin.y - 12,
                width: nodeWidth + 32,
                height: nodeHeight + 24
            )
            if hitRect.contains(point) {
                return project.id
            }
        }
        return nil
    }

    private func isValidDropTarget(_ targetID: UUID) -> Bool {
        guard let sourceID = connectingFromProjectID else { return false }
        return group.canAddConnection(from: sourceID, to: targetID)
    }

    private func handleBackgroundTap(at point: CGPoint) {
        var bestConnectionID: UUID?
        var bestDistance: CGFloat = 12

        for conn in validConnections {
            let start = outputPortPoint(for: conn.fromProjectID)
            let end = inputPortPoint(for: conn.toProjectID)
            let distance = minDistanceToBezier(point: point, from: start, to: end)
            if distance < bestDistance {
                bestDistance = distance
                bestConnectionID = conn.id
            }
        }

        selectedConnectionID = bestConnectionID
        selectedNodeID = nil
    }

    private func minDistanceToBezier(point: CGPoint, from start: CGPoint, to end: CGPoint) -> CGFloat {
        var minDist = CGFloat.greatestFiniteMagnitude
        var t: CGFloat = 0.0
        while t <= 1.0001 {
            let sample = bezierPoint(t: min(t, 1.0), from: start, to: end)
            let dist = hypot(point.x - sample.x, point.y - sample.y)
            if dist < minDist {
                minDist = dist
            }
            t += 0.05
        }
        return minDist
    }
}

// MARK: - Node Card

private enum NodeHoverState {
    case none
    case validTarget
    case invalidTarget
}

private struct GroupGraphNodeView: View {
    let project: Project
    @ObservedObject var session: RunnerSession
    let metrics: ProcessResourceMetrics?
    let waveIndex: Int
    let isSelected: Bool
    let isConnectingSource: Bool
    let hoverState: NodeHoverState
    let nodeWidth: CGFloat
    let nodeHeight: CGFloat
    let portRadius: CGFloat
    let connectableTargets: [Project]
    let outgoingConnections: [GroupConnection]
    let projectNamesByID: [UUID: String]
    let onTapSelect: () -> Void
    let onDoubleTapOpen: () -> Void
    let onConnectTo: (UUID) -> Void
    let onDisconnect: (UUID) -> Void
    let outputPortDragGesture: AnyGesture<DragGesture.Value>

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var borderColor: Color {
        switch hoverState {
        case .validTarget:
            return .green
        case .invalidTarget:
            return .red
        case .none:
            if isSelected || isConnectingSource {
                return .accentColor
            }
            if session.portConflict != nil {
                return .orange
            }
            if session.state == .running {
                return .green.opacity(0.6)
            }
            return Color(nsColor: .separatorColor).opacity(colorSchemeContrast == .increased ? 0.9 : 0.6)
        }
    }

    private var borderWidth: CGFloat {
        switch hoverState {
        case .validTarget, .invalidTarget:
            return 2.2
        case .none:
            if isSelected || isConnectingSource {
                return 2.0
            }
            if session.portConflict != nil {
                return 1.8
            }
            return 1.0
        }
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    ZStack(alignment: .bottomTrailing) {
                        ProjectIconView(project: project, size: 24)
                        Circle()
                            .fill(session.state.statusColor)
                            .frame(width: 8, height: 8)
                            .overlay(
                                Circle()
                                    .stroke(Color(nsColor: .controlBackgroundColor), lineWidth: 1.5)
                            )
                            .offset(x: 2, y: 2)
                            .accessibilityHidden(true)
                    }

                    Text(project.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("W\(waveIndex + 1)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14))
                        .foregroundColor(.accentColor)
                        .clipShape(Capsule())
                }

                HStack(spacing: 6) {
                    if let port = project.port {
                        Text(":\(String(port))")
                            .font(.caption2.monospacedDigit().weight(.medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    Text(project.effectiveCommandTemplate)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    if let conflict = session.portConflict {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundColor(.orange)
                            .accessibilityHidden(true)
                        Text("Port :\(String(conflict.port)) in use")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(.orange)
                            .lineLimit(1)
                    } else {
                        Circle()
                            .fill(session.state.statusColor)
                            .frame(width: 6, height: 6)
                        if let metrics, metrics.processCount > 0, session.state == .running {
                            Text("\(metrics.formattedCPU) · \(metrics.formattedMemory)")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        } else {
                            Text(session.state.displayText)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    Button {
                        if session.state.isActive {
                            session.stop()
                        } else {
                            session.start()
                        }
                    } label: {
                        Image(systemName: session.state.isActive ? "stop.fill" : "play.fill")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help(session.state.isActive ? "Stop \(project.name)" : "Start \(project.name)")
                    .accessibilityLabel(session.state.isActive ? "Stop \(project.name)" : "Start \(project.name)")

                    Button {
                        onDoubleTapOpen()
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(.secondary)
                    .help("Open \(project.name) logs & details")
                    .accessibilityLabel("Open \(project.name) logs and details")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(width: nodeWidth, height: nodeHeight)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
            .shadow(color: Color.black.opacity(0.12), radius: isSelected ? 6 : 3, x: 0, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onTapGesture(count: 2) {
                onDoubleTapOpen()
            }
            .onTapGesture(count: 1) {
                onTapSelect()
            }
            .contextMenu {
                Button(session.state.isActive ? "Stop \(project.name)" : "Start \(project.name)") {
                    if session.state.isActive {
                        session.stop()
                    } else {
                        session.start()
                    }
                }
                Button("Open Logs & Details") {
                    onDoubleTapOpen()
                }
                if !connectableTargets.isEmpty {
                    Divider()
                    Menu("Connect To…") {
                        ForEach(connectableTargets) { target in
                            Button(target.name) {
                                onConnectTo(target.id)
                            }
                        }
                    }
                }
                if !outgoingConnections.isEmpty {
                    Menu("Remove Link To…") {
                        ForEach(outgoingConnections) { conn in
                            let targetName = projectNamesByID[conn.toProjectID] ?? "Project"
                            Button(targetName, role: .destructive) {
                                onDisconnect(conn.id)
                            }
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(project.name), Wave \(waveIndex + 1), \(session.state.displayText)")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            .accessibilityAction(named: "Select node") {
                onTapSelect()
            }
            .accessibilityAction(named: "Open logs") {
                onDoubleTapOpen()
            }

            // Input port (left)
            portCircle(
                fill: hoverState == .validTarget ? .green : (hoverState == .invalidTarget ? .red : Color(nsColor: .controlBackgroundColor)),
                stroke: hoverState == .validTarget ? .green : (hoverState == .invalidTarget ? .red : .secondary)
            )
            .offset(x: -nodeWidth / 2)
            .allowsHitTesting(false)

            // Output port (right)
            portCircle(
                fill: isConnectingSource ? .accentColor : Color(nsColor: .controlBackgroundColor),
                stroke: isConnectingSource ? .accentColor : .accentColor.opacity(0.85)
            )
            .frame(width: portRadius * 3.5, height: portRadius * 3.5)
            .contentShape(Circle())
            .offset(x: nodeWidth / 2)
            .gesture(outputPortDragGesture)
            .help("Drag to another project's input port to connect")
        }
        .frame(width: nodeWidth, height: nodeHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(project.name), Wave \(waveIndex + 1), \(session.state.displayText)")
    }

    private func portCircle(fill: Color, stroke: Color) -> some View {
        Circle()
            .fill(fill)
            .frame(width: portRadius * 2, height: portRadius * 2)
            .overlay(
                Circle()
                    .stroke(stroke, lineWidth: 1.8)
            )
    }
}
