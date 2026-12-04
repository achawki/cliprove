import AppKit
import ClipboardCore
import ServiceManagement
import SwiftUI

private let accent = Color(red: 0.19, green: 0.61, blue: 0.48)

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @FocusState private var searchFocused: Bool
    @State private var confirmingClear = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.showingSettings {
                SettingsView(model: model)
            } else {
                search
                HStack {
                    Text(model.query.isEmpty ? "RECENT CLIPS" : "SEARCH RESULTS")
                        .font(.system(size: 10, weight: .semibold, design: .rounded)).tracking(1.2)
                    Spacer()
                    Text("\(model.filtered.count) / \(model.history.limit)").monospacedDigit().font(.system(size: 11))
                }
                .foregroundStyle(.secondary).padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 10)
                clips
                footer
            }
        }
        .frame(width: 420, height: 620)
        .background(colorScheme == .dark ? Color(red: 0.10, green: 0.12, blue: 0.13) : Color(red: 0.97, green: 0.97, blue: 0.95))
        .tint(accent)
        .onAppear { searchFocused = true }
        .onChange(of: model.query) { _, _ in model.normalizeSelection() }
        .onChange(of: model.showingSettings) { _, value in if !value { searchFocused = true } }
        .onKeyPress(.upArrow) {
            guard !model.showingSettings else { return .ignored }
            model.moveSelection(-1); return .handled
        }
        .onKeyPress(.downArrow) {
            guard !model.showingSettings else { return .ignored }
            model.moveSelection(1); return .handled
        }
        .onKeyPress(.return) {
            guard !model.showingSettings, let clip = model.selected else { return .ignored }
            model.paste(clip); return .handled
        }
        .onExitCommand { model.onDismiss?() }
        .alert("Clear clipboard history?", isPresented: $confirmingClear) {
            Button("Cancel", role: .cancel) { }
            Button("Clear history", role: .destructive) { model.clear() }
        } message: { Text("All clips in Cliprove will be removed. Your current system clipboard stays available.") }
        .alert("Clipboard action", isPresented: Binding(get: { model.copyError != nil }, set: { if !$0 { model.copyError = nil } })) {
            Button("OK") { model.copyError = nil }
        } message: { Text(model.copyError ?? "") }
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(accent.gradient)
                Image(systemName: "document.on.clipboard").font(.system(size: 22, weight: .medium)).foregroundStyle(.white)
            }.frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text("Cliprove").font(.system(size: 19, weight: .semibold, design: .rounded))
                Text(model.showingSettings ? "A little more your way." : "A little room for what you copy.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.showingSettings.toggle()
                model.refreshLoginStatus()
            } label: {
                Image(systemName: model.showingSettings ? "xmark" : "slider.horizontal.3")
                    .font(.system(size: 14)).frame(width: 30, height: 30)
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help(model.showingSettings ? "Back to history" : "Settings")
            .accessibilityLabel(model.showingSettings ? "Back to history" : "Settings")
        }.padding(22)
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search your clipboard…", text: $model.query)
                .textFieldStyle(.plain).font(.system(size: 14))
                .focused($searchFocused)
                .onSubmit { if let clip = model.selected { model.paste(clip) } }
                .accessibilityLabel("Search clipboard history")
            if !model.query.isEmpty {
                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            } else {
                Text(model.shortcut.label).font(.system(size: 11, design: .monospaced)).foregroundStyle(.tertiary)
            }
        }
        .padding(13)
        .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.08)))
        .padding(.horizontal, 18)
    }

    private var clips: some View {
        Group {
            if model.filtered.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: model.query.isEmpty ? "clipboard" : "magnifyingglass")
                        .font(.system(size: 34, weight: .ultraLight)).foregroundStyle(accent)
                        .padding(20).background(accent.opacity(0.08), in: Circle())
                    Text(model.query.isEmpty ? (model.isPaused ? "Taking a little break" : "Your next copy starts here") : "No matching clips")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                    Text(model.query.isEmpty ? (model.isPaused ? "Resume capture to collect new clips." : "Copy text or an image anywhere.\nIt'll be here when you need it.") : "Try a different word or an app name.")
                        .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(4)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(model.filtered) { clip in
                                ClipRow(clip: clip, selected: model.selected?.id == clip.id, copy: { model.copy(clip) })
                                    .id(clip.id)
                                    .contextMenu {
                                        Button("Paste", systemImage: "clipboard") { model.paste(clip) }
                                        Button("Copy", systemImage: "doc.on.doc") { model.copy(clip) }
                                        Button("Remove", systemImage: "trash", role: .destructive) { model.remove(clip) }
                                    }
                            }
                        }.padding(.horizontal, 12).padding(.bottom, 12)
                    }
                    .onChange(of: model.selectedID) { _, id in if let id { proxy.scrollTo(id) } }
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 13) {
            if let error = model.shortcutError {
                Text(error).font(.caption).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 6) {
                Image(systemName: model.isPaused ? "pause.circle.fill" : "memorychip")
                Text(model.isPaused ? "Capture paused" : "Only in memory")
                Spacer()
                Text("↑↓ select   ↵ paste").font(.system(size: 10, design: .monospaced))
            }.font(.system(size: 11)).foregroundStyle(.secondary)
            HStack {
                Button { model.isPaused.toggle() } label: {
                    Label(model.isPaused ? "Resume" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill")
                }
                Spacer()
                Button("Clear history") { confirmingClear = true }.disabled(model.history.clips.isEmpty)
                Divider().frame(height: 12).padding(.horizontal, 6)
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(18).background(.primary.opacity(0.025))
        .overlay(alignment: .top) { Divider().opacity(0.5) }
    }
}

private struct ClipRow: View {
    let clip: Clip
    let selected: Bool
    let copy: () -> Void
    @State private var hovering = false

    private var isLink: Bool {
        guard case .text(let text) = clip.payload else { return false }
        return text.hasPrefix("https://") || text.hasPrefix("http://")
    }

    var body: some View {
        Button(action: copy) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: clip.payload.isImage ? "photo" : isLink ? "link" : "text.alignleft")
                    .font(.system(size: 15)).foregroundStyle(selected ? accent : .secondary)
                    .frame(width: 32, height: 34)
                    .background(selected ? accent.opacity(0.10) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 8) {
                    if case .image(let data, _) = clip.payload, let image = NSImage(data: data) {
                        Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 260, maxHeight: 90, alignment: .leading)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    } else {
                        Text(String(clip.payload.searchText.prefix(320)))
                            .font(.system(size: 13, weight: selected ? .medium : .regular))
                            .lineLimit(2).multilineTextAlignment(.leading).lineSpacing(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 5) {
                        Text(clip.source).lineLimit(1)
                        Text("·")
                        Text(clip.copiedAt, style: .relative)
                        Spacer()
                        if selected || hovering { Image(systemName: "return").foregroundStyle(accent) }
                    }.font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? accent.opacity(0.07) : hovering ? Color.primary.opacity(0.035) : .clear,
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? accent.opacity(0.30) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityLabel("Copy \(clip.payload.isImage ? "image" : String(clip.payload.searchText.prefix(100))) from \(clip.source)")
    }
}

private struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("YOUR WORKFLOW") {
                    VStack(alignment: .leading, spacing: 15) {
                        Picker("Open history", selection: Binding(get: { model.shortcut }, set: model.setShortcut)) {
                            ForEach(ShortcutChoice.allCases) { Text($0.label).tag($0) }
                        }
                        if let error = model.shortcutError { Text(error).font(.caption).foregroundStyle(.orange) }
                        Divider()
                        Stepper(value: Binding(get: { model.history.limit }, set: model.setLimit), in: 1...1_000, step: 10) {
                            HStack {
                                Text("History limit")
                                Spacer()
                                TextField("Limit", value: Binding(get: { model.history.limit }, set: model.setLimit), format: .number)
                                    .multilineTextAlignment(.trailing).frame(width: 55).textFieldStyle(.roundedBorder)
                                    .accessibilityLabel("Maximum clips")
                            }
                        }
                        Text("1–1,000 clips. The oldest clips leave first.").font(.caption).foregroundStyle(.secondary)
                        Divider()
                        Toggle("Launch at login", isOn: Binding(
                            get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                            set: model.setLaunchAtLogin
                        )).toggleStyle(.switch).controlSize(.small).disabled(model.isPreview)
                        if model.loginStatus == .requiresApproval {
                            Button("Allow in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
                                .font(.caption)
                        }
                        if let error = model.loginError { Text(error).font(.caption).foregroundStyle(.orange) }
                    }
                }
                section("A SHORT MEMORY, BY DESIGN") {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("History lives only in this session", systemImage: "memorychip")
                        Text("Your clips disappear when Cliprove quits. Clipboard content is never saved to a file or sent over the network. Only your preferences are saved.")
                            .font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(3)
                        Divider()
                        Label("Sensitive clips are skipped", systemImage: "lock.shield")
                        Text("Confidential clipboard markers, known password apps, and secure keyboard entry are respected. Unmarked passwords can still look like normal text. Pause capture before copying a secret from other apps.")
                            .font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(3)
                    }
                }
                HStack {
                    Text("\(model.history.clips.count) clips · \(model.memoryLabel)")
                    Spacer()
                    Text("Cliprove \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                }.font(.system(size: 10)).foregroundStyle(.tertiary)
            }.padding(.horizontal, 22).padding(.bottom, 22)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 10, weight: .semibold, design: .rounded)).tracking(1).foregroundStyle(.secondary)
            content().font(.system(size: 13)).padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
