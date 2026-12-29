import SwiftUI

struct SecondarySectionView: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(store.railSection.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(GroveColors.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 38)
            .padding(.bottom, 12)

            Divider().background(GroveColors.divider)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    switch store.railSection {
                    case .queue: queueContent
                    case .rss: rssContent
                    case .activity: statsContent
                    case .alerts: alertsContent
                    case .transfers: EmptyView()
                    }
                }
                .padding(24)
            }
        }
    }

    private var queueContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Manage transfer priority order and active slot limits.")
                .font(.system(size: 12.5))
                .foregroundStyle(GroveColors.textSecondary)

            ForEach(store.torrents.sorted(by: { $0.queuePosition < $1.queuePosition })) { item in
                HStack(spacing: 12) {
                    Text("#\(item.queuePosition)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(GroveColors.textMuted)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(GroveColors.textPrimary)
                            .lineLimit(1)
                        Text("\(item.state.displayLabel) · \(Formatters.percent(item.progress))")
                            .font(.system(size: 11))
                            .foregroundStyle(GroveColors.textSecondary)
                    }
                    Spacer()
                    Button {
                        store.moveQueue(torrentID: item.id, delta: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    Button {
                        store.moveQueue(torrentID: item.id, delta: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: GroveRadii.card).fill(GroveColors.cardFill))
                .overlay(RoundedRectangle(cornerRadius: GroveRadii.card).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
            }
        }
    }

    private var rssContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("FEEDS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(GroveColors.textMuted)
                ForEach(store.rssFeeds) { feed in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(feed.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(GroveColors.textPrimary)
                            Text(feed.url)
                                .font(.system(size: 11))
                                .foregroundStyle(GroveColors.textMuted)
                        }
                        Spacer()
                        Text("\(feed.itemCount) items")
                            .font(.system(size: 11))
                            .foregroundStyle(GroveColors.textSecondary)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: GroveRadii.card).fill(GroveColors.cardFill))
                    .overlay(RoundedRectangle(cornerRadius: GroveRadii.card).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("AUTO-DOWNLOAD RULES")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(GroveColors.textMuted)
                ForEach(store.rssRules) { rule in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(rule.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(GroveColors.textPrimary)
                            Text("Match: \(rule.includePattern) · Exclude: \(rule.excludePattern.isEmpty ? "none" : rule.excludePattern)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(GroveColors.textMuted)
                        }
                        Spacer()
                        Text(rule.enabled ? "Active" : "Paused")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(rule.enabled ? GroveColors.forest : GroveColors.textMuted)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: GroveRadii.card).fill(GroveColors.cardFill))
                    .overlay(RoundedRectangle(cornerRadius: GroveRadii.card).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
                }
            }

            Text("Automatic RSS polling & regex matching execute once the Stage 2/3 engine is connected.")
                .font(.system(size: 11.5))
                .foregroundStyle(GroveColors.textMuted)
        }
    }

    private var statsContent: some View {
        let totalDown = store.torrents.reduce(Int64(0)) { $0 + $1.downloadedBytes }
        let totalUp = store.torrents.reduce(Int64(0)) { $0 + $1.uploadedBytes }

        return VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                metricCard("Download Rate", Formatters.speed(store.totalDownloadRate), GroveColors.forest)
                metricCard("Upload Rate", Formatters.speed(store.totalUploadRate), GroveColors.duskBlue)
                metricCard("Active Transfers", "\(store.activeTorrents.count)", GroveColors.textPrimary)
                metricCard("Total Downloaded", Formatters.bytes(totalDown), GroveColors.textPrimary)
                metricCard("Total Uploaded", Formatters.bytes(totalUp), GroveColors.textPrimary)
                metricCard("Session Status", store.engineConnected ? "Live" : "Sample", store.engineConnected ? GroveColors.forest : GroveColors.accentOrange)
            }
        }
    }

    private var alertsContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(store.alerts) { alert in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(alert.isImportant ? GroveColors.accentOrange : GroveColors.forest)
                        .frame(width: 7, height: 7)
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alert.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(GroveColors.textPrimary)
                        Text(alert.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(GroveColors.textSecondary)
                    }
                    Spacer()
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: GroveRadii.card).fill(GroveColors.cardFill))
                .overlay(RoundedRectangle(cornerRadius: GroveRadii.card).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
            }
        }
    }

    private func metricCard(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(GroveColors.textMuted)
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: GroveRadii.card).fill(GroveColors.cardFill))
        .overlay(RoundedRectangle(cornerRadius: GroveRadii.card).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
    }
}
