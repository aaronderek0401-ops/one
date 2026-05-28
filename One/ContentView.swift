//
//  ContentView.swift
//  One
//
//  Created by Zijian DING on 27/5/2026.
//

import Combine
import SwiftUI

struct ContentView: View {
    @State private var viewer: Partner = .me
    @State private var activePaper = PaperThread.sampleActive
    @State private var archivedPapers = PaperThread.sampleArchive
    @State private var draftText = ""
    @State private var selectedStamp: Stamp = .hug
    @State private var selectedFlight = FlightOption.all[1]
    @State private var now = Date()
    @State private var selectedTab = 0
    @FocusState private var isWritingFocused: Bool

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var canWrite: Bool {
        guard case let .draft(holder) = activePaper.status else { return false }
        return holder == viewer && !activePaper.isFull
    }

    var body: some View {
        ZStack {
            AmbientBackground()

            TabView(selection: $selectedTab) {
                InboxScreen(
                    viewer: $viewer,
                    paper: activePaper,
                    archivedCount: archivedPapers.count,
                    now: now,
                    selectedTab: $selectedTab,
                    startNewPaper: startNewPaper
                )
                .tag(0)
                .tabItem {
                    Label("信箱", systemImage: "paperplane.fill")
                }

                WritingScreen(
                    viewer: $viewer,
                    draftText: $draftText,
                    selectedStamp: $selectedStamp,
                    selectedFlight: $selectedFlight,
                    paper: activePaper,
                    now: now,
                    canWrite: canWrite,
                    isWritingFocused: $isWritingFocused,
                    sendAction: writeAndSend,
                    startNewPaper: startNewPaper
                )
                .tag(1)
                .tabItem {
                    Label("写纸", systemImage: "pencil.and.scribble")
                }

                ArchiveScreen(papers: archivedPapers)
                    .tag(2)
                    .tabItem {
                        Label("信册", systemImage: "book.closed.fill")
                    }
            }
            .tint(Color.paperCoral)
        }
        .onReceive(timer) { date in
            now = date
            markPaperArrivedIfNeeded(at: date)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    isWritingFocused = false
                }
            }
        }
    }

    private func writeAndSend() {
        let trimmedText = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty, canWrite else { return }

        activePaper.messages.append(
            PaperMessage(author: viewer, text: trimmedText, date: Date(), stamp: selectedStamp)
        )
        draftText = ""
        isWritingFocused = false

        guard !activePaper.isFull else {
            sealActivePaper()
            return
        }

        let departure = Date()
        activePaper.flightCount += 1
        activePaper.status = .flying(
            from: viewer,
            to: viewer.other,
            departure: departure,
            arrival: departure.addingTimeInterval(TimeInterval(selectedFlight.seconds))
        )
        selectedTab = 0
    }

    private func markPaperArrivedIfNeeded(at date: Date) {
        guard case let .flying(_, to, _, arrival) = activePaper.status, date >= arrival else {
            return
        }
        activePaper.status = .draft(holder: to)
    }

    private func sealActivePaper() {
        guard activePaper.status != .archived else { return }
        activePaper.status = .archived
        activePaper.archivedAt = Date()
        archivedPapers.insert(activePaper, at: 0)
        selectedTab = 2
    }

    private func startNewPaper() {
        activePaper = PaperThread(
            title: "第 \(archivedPapers.count + 1) 张慢递纸",
            messages: [],
            capacity: 8,
            status: .draft(holder: viewer),
            flightCount: 0
        )
        draftText = ""
        selectedTab = 1
    }
}

private struct InboxScreen: View {
    @Binding var viewer: Partner
    let paper: PaperThread
    let archivedCount: Int
    let now: Date
    @Binding var selectedTab: Int
    let startNewPaper: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HeroCard()

                RoleSwitcher(viewer: $viewer)

                FlightStatusCard(
                    paper: paper,
                    viewer: viewer,
                    now: now,
                    primaryAction: {
                        if paper.status == .archived {
                            startNewPaper()
                        } else {
                            selectedTab = 1
                        }
                    }
                )

                PaperCanvas(paper: paper, compact: true)

                GlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("适合发小红书的记忆点")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(Color.ink)

                        Text("不是消息气泡，而是一张被两个人来回折过的纸。每次飞行都有等待，每张写满后都会变成一本信册里的回忆。")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundStyle(Color.ink.opacity(0.68))
                            .lineSpacing(4)

                        HStack(spacing: 10) {
                            MiniMetric(title: "已封存", value: "\(archivedCount)")
                            MiniMetric(title: "本纸往返", value: "\(paper.flightCount)")
                            MiniMetric(title: "已写", value: "\(paper.messages.count)/\(paper.capacity)")
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
    }
}

private struct WritingScreen: View {
    @Binding var viewer: Partner
    @Binding var draftText: String
    @Binding var selectedStamp: Stamp
    @Binding var selectedFlight: FlightOption
    let paper: PaperThread
    let now: Date
    let canWrite: Bool
    let isWritingFocused: FocusState<Bool>.Binding
    let sendAction: () -> Void
    let startNewPaper: () -> Void

    private var trimmedDraft: String {
        draftText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(
                    eyebrow: "共同写一张纸",
                    title: "写下这一句，再折给对方",
                    subtitle: "一张纸最多写 8 次。写满后，它会自动封存到你们的信册。"
                )

                RoleSwitcher(viewer: $viewer)

                PaperCanvas(paper: paper, compact: false)

                if paper.status == .archived {
                    SealedPaperPanel(startNewPaper: startNewPaper)
                } else if canWrite {
                    ComposerCard(
                        draftText: $draftText,
                        selectedStamp: $selectedStamp,
                        selectedFlight: $selectedFlight,
                        isWritingFocused: isWritingFocused,
                        sendAction: sendAction,
                        isSendDisabled: trimmedDraft.isEmpty
                    )
                } else {
                    WaitingPanel(paper: paper, viewer: viewer, now: now)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 96)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
    }
}

private struct ArchiveScreen: View {
    let papers: [PaperThread]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(
                    eyebrow: "我们的信册",
                    title: "写满的纸，会留在这里",
                    subtitle: "它不是聊天记录，而是一张共同写完、共同折过很多次的纸。"
                )

                if papers.isEmpty {
                    EmptyArchiveCard()
                } else {
                    ForEach(papers) { paper in
                        ArchiveCard(paper: paper)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
    }
}

private struct HeroCard: View {
    var body: some View {
        GlassCard(padding: 22) {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("慢递纸飞机")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.ink)

                        Text("异地情侣的非即时通信")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(Color.ink.opacity(0.62))
                    }

                    Spacer()

                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color.paperPeach, Color.paperCoral],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 66, height: 66)
                            .shadow(color: Color.paperCoral.opacity(0.35), radius: 18, y: 10)

                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.white)
                            .rotationEffect(.degrees(-14))
                    }
                }

                Text("把一句话写在同一张纸上，折成纸飞机，慢慢飞到对方那里。写满以后，这张纸就成为一段关系里的小回忆。")
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(Color.ink.opacity(0.72))
                    .lineSpacing(5)
            }
        }
    }
}

private struct ScreenHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(Color.paperCoral)

            Text(title)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.ink)

            Text(subtitle)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color.ink.opacity(0.62))
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RoleSwitcher: View {
    @Binding var viewer: Partner

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Partner.allCases) { partner in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
                        viewer = partner
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: partner.symbol)
                        Text(partner.displayName)
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(viewer == partner ? .white : Color.ink.opacity(0.68))
                    .background {
                        if viewer == partner {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [partner.accent, partner.accent.opacity(0.72)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        } else {
                            Capsule()
                                .fill(.white.opacity(0.48))
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.white.opacity(0.42), in: Capsule())
        .overlay {
            Capsule()
                .stroke(.white.opacity(0.7), lineWidth: 1)
        }
    }
}

private struct FlightStatusCard: View {
    let paper: PaperThread
    let viewer: Partner
    let now: Date
    let primaryAction: () -> Void

    var body: some View {
        GlassCard {
            HStack(spacing: 16) {
                StatusBadge(paper: paper, viewer: viewer, now: now)

                VStack(alignment: .leading, spacing: 8) {
                    Text(statusTitle)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.ink)

                    Text(statusDetail)
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.62))
                        .lineSpacing(3)

                    Button(action: primaryAction) {
                        Text(primaryButtonTitle)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .foregroundStyle(.white)
                            .background(Color.paperCoral, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var statusTitle: String {
        switch paper.status {
        case let .draft(holder):
            return holder == viewer ? "纸飞机落在你手里" : "这张纸在 \(holder.displayName) 手里"
        case let .flying(_, to, _, arrival):
            if now >= arrival {
                return "纸飞机已经抵达 \(to.displayName)"
            }
            return "纸飞机正在飞向 \(to.displayName)"
        case .archived:
            return "这张纸已经写满封存"
        }
    }

    private var statusDetail: String {
        switch paper.status {
        case let .draft(holder):
            return holder == viewer ? "现在可以继续写一句，然后折成纸飞机送过去。" : "先等对方写完并折回来。这里不会出现已读未回的压力。"
        case let .flying(_, _, _, arrival):
            return now >= arrival ? "切换到收信的一方，就可以拆开继续写。" : "预计 \(arrival.formatted(date: .omitted, time: .shortened)) 抵达，还剩 \(remainingText(until: arrival, from: now))。"
        case .archived:
            return "它已经进入信册。想继续聊，就开启下一张空白纸。"
        }
    }

    private var primaryButtonTitle: String {
        paper.status == .archived ? "开启下一张纸" : "去写这张纸"
    }
}

private struct StatusBadge: View {
    let paper: PaperThread
    let viewer: Partner
    let now: Date

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.paperPeach.opacity(0.92), Color.paperCoral.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 72, height: 72)
                .shadow(color: Color.paperCoral.opacity(0.28), radius: 18, y: 10)

            Image(systemName: iconName)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
                .rotationEffect(.degrees(paper.isFlying ? -18 : 0))
        }
    }

    private var iconName: String {
        switch paper.status {
        case .draft:
            return "envelope.open.fill"
        case .flying:
            return "paperplane.fill"
        case .archived:
            return "checkmark.seal.fill"
        }
    }
}

private struct PaperCanvas: View {
    let paper: PaperThread
    var compact: Bool

    private var shownMessages: [PaperMessage] {
        compact ? Array(paper.messages.suffix(4)) : paper.messages
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(paper.title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.ink)

                    Text("这张纸已经被折过 \(paper.flightCount) 次")
                        .font(.system(.caption, design: .rounded, weight: .medium))
                        .foregroundStyle(Color.ink.opacity(0.5))
                }

                Spacer()

                Text("\(paper.messages.count)/\(paper.capacity)")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.paperCoral.opacity(0.12), in: Capsule())
                    .foregroundStyle(Color.paperCoral)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.paperSheetTop, Color.paperSheetBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Color.ink.opacity(0.08), radius: 24, y: 14)

                FoldLines()
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))

                VStack(alignment: .leading, spacing: compact ? 9 : 12) {
                    if paper.messages.isEmpty {
                        EmptyPaperHint()
                    } else {
                        ForEach(shownMessages) { message in
                            MessageInkView(message: message, compact: compact)
                        }

                        if compact && paper.messages.count > shownMessages.count {
                            Text("还有 \(paper.messages.count - shownMessages.count) 句写在这张纸上")
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .foregroundStyle(Color.ink.opacity(0.45))
                                .padding(.top, 2)
                        }
                    }

                    Spacer(minLength: 0)

                    ProgressView(value: Double(min(paper.messages.count, paper.capacity)), total: Double(paper.capacity))
                        .tint(Color.paperCoral)
                        .scaleEffect(x: 1, y: 0.8, anchor: .center)
                }
                .padding(compact ? 18 : 22)
            }
            .frame(minHeight: compact ? 310 : 500)
            .rotationEffect(.degrees(compact ? -0.8 : 0))
        }
    }
}

private struct FoldLines: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            Path { path in
                path.move(to: CGPoint(x: size.width * 0.5, y: 0))
                path.addLine(to: CGPoint(x: size.width * 0.5, y: size.height))
                path.move(to: CGPoint(x: 0, y: size.height * 0.28))
                path.addLine(to: CGPoint(x: size.width, y: size.height * 0.28))
                path.move(to: CGPoint(x: 0, y: size.height * 0.62))
                path.addLine(to: CGPoint(x: size.width, y: size.height * 0.62))
                path.move(to: CGPoint(x: size.width * 0.08, y: 0))
                path.addLine(to: CGPoint(x: size.width * 0.92, y: size.height))
            }
            .stroke(.white.opacity(0.42), style: StrokeStyle(lineWidth: 1, dash: [8, 8]))
        }
    }
}

private struct MessageInkView: View {
    let message: PaperMessage
    var compact: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(message.stamp.symbol)
                .font(.system(size: compact ? 17 : 20))
                .frame(width: compact ? 30 : 34, height: compact ? 30 : 34)
                .background(.white.opacity(0.72), in: Circle())

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(message.author.displayName)
                        .font(.system(.caption, design: .rounded, weight: .bold))

                    Text(message.date.formatted(date: .omitted, time: .shortened))
                        .font(.system(.caption2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.36))
                }

                Text(message.text)
                    .font(.system(compact ? .subheadline : .body, design: .rounded))
                    .foregroundStyle(Color.ink.opacity(0.78))
                    .lineLimit(compact ? 2 : nil)
                    .lineSpacing(3)
            }

            Spacer(minLength: 0)
        }
        .padding(compact ? 11 : 13)
        .background(message.author.bubbleColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.white.opacity(0.62), lineWidth: 1)
        }
        .rotationEffect(.degrees(message.author == .me ? -0.25 : 0.3))
    }
}

private struct EmptyPaperHint: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.image")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.paperCoral.opacity(0.7))

            Text("这张纸还是空白的")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(Color.ink)

            Text("先写第一句，再把它折成纸飞机。")
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color.ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity, minHeight: 210)
    }
}

private struct ComposerCard: View {
    @Binding var draftText: String
    @Binding var selectedStamp: Stamp
    @Binding var selectedFlight: FlightOption
    let isWritingFocused: FocusState<Bool>.Binding
    let sendAction: () -> Void
    let isSendDisabled: Bool

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 18) {
                Text("写在纸上的下一句")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.ink)

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.white.opacity(0.58))
                        .overlay {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(.white.opacity(0.8), lineWidth: 1)
                        }

                    TextEditor(text: $draftText)
                        .focused(isWritingFocused)
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(Color.ink)
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .frame(minHeight: 124)

                    if draftText.isEmpty {
                        Text("比如：今天很想你，但我想慢一点告诉你。")
                            .font(.system(.body, design: .rounded))
                            .foregroundStyle(Color.ink.opacity(0.35))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                }

                StampPicker(selectedStamp: $selectedStamp)

                FlightPicker(selectedFlight: $selectedFlight)

                Button(action: sendAction) {
                    HStack {
                        Image(systemName: "paperplane.fill")
                        Text("折成纸飞机")
                    }
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundStyle(.white)
                    .background {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: isSendDisabled ? [.gray.opacity(0.35), .gray.opacity(0.25)] : [Color.paperCoral, Color.paperRose],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                    .shadow(color: isSendDisabled ? .clear : Color.paperCoral.opacity(0.35), radius: 18, y: 10)
                }
                .buttonStyle(.plain)
                .disabled(isSendDisabled)
            }
        }
    }
}

private struct StampPicker: View {
    @Binding var selectedStamp: Stamp

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("给这次飞行贴一枚邮票")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.56))

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Stamp.allCases) { stamp in
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                selectedStamp = stamp
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Text(stamp.symbol)
                                    .font(.system(size: 22))
                                Text(stamp.rawValue)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                            }
                            .frame(width: 78, height: 72)
                            .foregroundStyle(selectedStamp == stamp ? .white : Color.ink.opacity(0.66))
                            .background {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(selectedStamp == stamp ? stamp.gradient : LinearGradient(colors: [.white.opacity(0.58), .white.opacity(0.36)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
    }
}

private struct FlightPicker: View {
    @Binding var selectedFlight: FlightOption

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择抵达速度")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.56))

            VStack(spacing: 10) {
                ForEach(FlightOption.all) { option in
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            selectedFlight = option
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.symbol)
                                .font(.system(size: 17, weight: .bold))
                                .frame(width: 34, height: 34)
                                .foregroundStyle(selectedFlight == option ? .white : Color.paperCoral)
                                .background(selectedFlight == option ? Color.paperCoral : Color.paperCoral.opacity(0.12), in: Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                Text(option.title)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                Text(option.subtitle)
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Color.ink.opacity(0.48))
                            }

                            Spacer()

                            if selectedFlight == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.paperCoral)
                            }
                        }
                        .padding(12)
                        .foregroundStyle(Color.ink)
                        .background(.white.opacity(selectedFlight == option ? 0.72 : 0.42), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct WaitingPanel: View {
    let paper: PaperThread
    let viewer: Partner
    let now: Date

    var body: some View {
        GlassCard {
            HStack(spacing: 14) {
                Image(systemName: "hourglass")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Color.paperCoral)
                    .frame(width: 56, height: 56)
                    .background(Color.paperCoral.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.ink)

                    Text(detail)
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.62))
                        .lineSpacing(3)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var title: String {
        switch paper.status {
        case let .draft(holder):
            return "这张纸现在在 \(holder.displayName) 手里"
        case .flying:
            return "纸飞机还在路上"
        case .archived:
            return "这张纸已封存"
        }
    }

    private var detail: String {
        switch paper.status {
        case .draft:
            return "等对方写完再折回来。这里故意不做即时聊天。"
        case let .flying(_, to, _, arrival):
            let target = to == viewer ? "你" : to.displayName
            return "它正在飞向 \(target)，还剩 \(remainingText(until: arrival, from: now))。"
        case .archived:
            return "去信册里查看，或者开启下一张空白纸。"
        }
    }
}

private struct SealedPaperPanel: View {
    let startNewPaper: () -> Void

    var body: some View {
        GlassCard {
            VStack(spacing: 14) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(Color.paperCoral)

                Text("这张纸已经写满")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.ink)

                Text("它已经被放进信册。想继续聊，就从下一张空白纸开始。")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Color.ink.opacity(0.62))
                    .multilineTextAlignment(.center)

                Button(action: startNewPaper) {
                    Text("开启下一张空白纸")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .foregroundStyle(.white)
                        .background(Color.paperCoral, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct ArchiveCard: View {
    let paper: PaperThread

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(paper.title)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(Color.ink)

                        Text("共 \(paper.messages.count) 句 · 往返 \(paper.flightCount) 次")
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .foregroundStyle(Color.ink.opacity(0.48))
                    }

                    Spacer()

                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(Color.paperCoral)
                }

                PaperCanvas(paper: paper, compact: true)
            }
        }
    }
}

private struct EmptyArchiveCard: View {
    var body: some View {
        GlassCard {
            VStack(spacing: 12) {
                Image(systemName: "book.closed")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(Color.paperCoral.opacity(0.75))
                Text("信册还空着")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.ink)
                Text("等第一张纸写满，它会被封存在这里。")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Color.ink.opacity(0.58))
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct MiniMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(Color.ink)
            Text(title)
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.46))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct GlassCard<Content: View>: View {
    let padding: CGFloat
    let content: Content

    init(padding: CGFloat = 18, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(.white.opacity(0.66), lineWidth: 1)
            }
            .shadow(color: Color.ink.opacity(0.07), radius: 24, y: 14)
    }
}

private struct AmbientBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.paperSky, Color.paperCream, Color.paperBlush],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color.paperRose.opacity(0.28))
                .frame(width: 260, height: 260)
                .blur(radius: 26)
                .offset(x: 130, y: -260)

            Circle()
                .fill(Color.paperPeach.opacity(0.3))
                .frame(width: 340, height: 340)
                .blur(radius: 38)
                .offset(x: -170, y: 220)
        }
        .ignoresSafeArea()
    }
}

private enum Partner: String, CaseIterable, Identifiable {
    case me
    case lover

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .me:
            return "我"
        case .lover:
            return "对方"
        }
    }

    var other: Partner {
        self == .me ? .lover : .me
    }

    var symbol: String {
        switch self {
        case .me:
            return "person.fill"
        case .lover:
            return "heart.fill"
        }
    }

    var accent: Color {
        switch self {
        case .me:
            return Color.paperCoral
        case .lover:
            return Color.paperLilac
        }
    }

    var bubbleColor: Color {
        switch self {
        case .me:
            return .white.opacity(0.7)
        case .lover:
            return Color.paperLavender.opacity(0.62)
        }
    }
}

private enum PaperStatus: Equatable {
    case draft(holder: Partner)
    case flying(from: Partner, to: Partner, departure: Date, arrival: Date)
    case archived
}

private struct PaperThread: Identifiable, Equatable {
    var id = UUID()
    var title: String
    var messages: [PaperMessage]
    var capacity: Int
    var status: PaperStatus
    var flightCount: Int
    var archivedAt: Date?

    var isFull: Bool {
        messages.count >= capacity
    }

    var isFlying: Bool {
        if case .flying = status { return true }
        return false
    }

    static var sampleActive: PaperThread {
        let base = Date().addingTimeInterval(-3_600)
        return PaperThread(
            title: "五月最后一张纸",
            messages: [
                PaperMessage(author: .me, text: "今天路上看到很好看的晚霞，第一反应是想拍给你。", date: base, stamp: .miss),
                PaperMessage(author: .lover, text: "那你下次不要只拍，记得也要说你在想我。", date: base.addingTimeInterval(820), stamp: .smile),
                PaperMessage(author: .me, text: "好。那我现在正式写在纸上：我今天很想你。", date: base.addingTimeInterval(1_640), stamp: .hug),
                PaperMessage(author: .lover, text: "收到。我把这句话夹在今天这一页里。", date: base.addingTimeInterval(2_480), stamp: .star)
            ],
            capacity: 8,
            status: .draft(holder: .me),
            flightCount: 4
        )
    }

    static var sampleArchive: [PaperThread] {
        let base = Date().addingTimeInterval(-86_400)
        var paper = PaperThread(
            title: "我们第一次试飞",
            messages: [
                PaperMessage(author: .me, text: "这张纸从墨尔本起飞。", date: base, stamp: .star),
                PaperMessage(author: .lover, text: "我在这边接住啦。", date: base.addingTimeInterval(500), stamp: .hug),
                PaperMessage(author: .me, text: "那我们以后就用它慢慢说话。", date: base.addingTimeInterval(1_200), stamp: .miss),
                PaperMessage(author: .lover, text: "不要催我秒回，但我会认真拆开。", date: base.addingTimeInterval(2_000), stamp: .smile),
                PaperMessage(author: .me, text: "成交。", date: base.addingTimeInterval(2_800), stamp: .star),
                PaperMessage(author: .lover, text: "盖章。", date: base.addingTimeInterval(3_600), stamp: .night)
            ],
            capacity: 6,
            status: .archived,
            flightCount: 6,
            archivedAt: base.addingTimeInterval(4_000)
        )
        paper.status = .archived
        return [paper]
    }
}

private struct PaperMessage: Identifiable, Equatable {
    var id = UUID()
    var author: Partner
    var text: String
    var date: Date
    var stamp: Stamp
}

private enum Stamp: String, CaseIterable, Identifiable {
    case miss = "想你"
    case hug = "抱抱"
    case night = "晚安"
    case tired = "有点累"
    case smile = "小开心"
    case star = "收藏"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .miss:
            return "💌"
        case .hug:
            return "🤍"
        case .night:
            return "🌙"
        case .tired:
            return "☁️"
        case .smile:
            return "✨"
        case .star:
            return "⭐️"
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var colors: [Color] {
        switch self {
        case .miss:
            return [Color.paperCoral, Color.paperRose]
        case .hug:
            return [Color.paperLilac, Color.paperCoral]
        case .night:
            return [Color.paperNavy, Color.paperLilac]
        case .tired:
            return [Color.paperSkyDeep, Color.paperLilac]
        case .smile:
            return [Color.paperPeach, Color.paperCoral]
        case .star:
            return [Color.paperGold, Color.paperPeach]
        }
    }
}

private struct FlightOption: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let seconds: Int
    let symbol: String

    init(title: String, subtitle: String, seconds: Int, symbol: String) {
        self.id = title
        self.title = title
        self.subtitle = subtitle
        self.seconds = seconds
        self.symbol = symbol
    }

    static let all = [
        FlightOption(title: "轻轻飞过去", subtitle: "10 秒抵达，适合现场演示", seconds: 10, symbol: "hare.fill"),
        FlightOption(title: "慢慢飞过去", subtitle: "30 秒抵达，保留等待感", seconds: 30, symbol: "paperplane.fill"),
        FlightOption(title: "等夜色送达", subtitle: "90 秒抵达，像一封晚安信", seconds: 90, symbol: "moon.stars.fill")
    ]
}

private func remainingText(until date: Date, from now: Date) -> String {
    let seconds = max(0, Int(date.timeIntervalSince(now).rounded(.up)))
    if seconds < 60 {
        return "\(seconds) 秒"
    }
    return "\(seconds / 60) 分 \(seconds % 60) 秒"
}

private extension Color {
    static let ink = Color(red: 0.23, green: 0.18, blue: 0.17)
    static let paperCream = Color(red: 1.00, green: 0.94, blue: 0.85)
    static let paperBlush = Color(red: 1.00, green: 0.84, blue: 0.78)
    static let paperSky = Color(red: 0.86, green: 0.93, blue: 1.00)
    static let paperSkyDeep = Color(red: 0.50, green: 0.68, blue: 0.92)
    static let paperPeach = Color(red: 1.00, green: 0.72, blue: 0.52)
    static let paperCoral = Color(red: 0.97, green: 0.39, blue: 0.34)
    static let paperRose = Color(red: 0.94, green: 0.36, blue: 0.58)
    static let paperLilac = Color(red: 0.56, green: 0.47, blue: 0.88)
    static let paperLavender = Color(red: 0.84, green: 0.78, blue: 1.00)
    static let paperNavy = Color(red: 0.18, green: 0.22, blue: 0.42)
    static let paperGold = Color(red: 0.97, green: 0.68, blue: 0.25)
    static let paperSheetTop = Color(red: 1.00, green: 0.98, blue: 0.91)
    static let paperSheetBottom = Color(red: 0.98, green: 0.90, blue: 0.78)
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
