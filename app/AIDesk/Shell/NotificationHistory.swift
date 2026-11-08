import AIDeskCore
import SwiftUI

/// The history button right after "Attention" and its count (phase 21, F28;
/// the user's own variant of 2026-11-06): a click opens the last 20
/// notifications as a popup.
struct NotificationHistoryButton: View {
    let model: AppModel

    var body: some View {
        Button {
            model.shell.showsNotificationHistory.toggle()
        } label: {
            Image(systemName: "clock.arrow.circlepath")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.rowHeight - DesignTokens.space4)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius, isOn: model.shell.showsNotificationHistory))
        .help("Notification History")
        .accessibilityLabel("Notification History")
        .accessibilityIdentifier("notification-history")
        .islandPopup(
            isPresented: model.shell.showsNotificationHistory, edge: .trailing,
            onClose: { model.shell.showsNotificationHistory = false },
            content: { NotificationHistoryPopup(model: model) })
    }
}

/// The last 20 notifications, newest first: a click on a row opens its
/// session; Clear History removes only the list, without a question.
struct NotificationHistoryPopup: View {
    let model: AppModel

    var body: some View {
        let notices = model.notificationHistory.notices
        VStack(alignment: .leading, spacing: 0) {
            Text("Notification History")
                .font(DesignTokens.bodyStrongFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .padding(.horizontal, DesignTokens.space12)
                .padding(.vertical, DesignTokens.space8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .separatorBelow()
            if notices.isEmpty {
                Text("No notifications yet")
                    .font(DesignTokens.bodyFont)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DesignTokens.space16)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(notices.enumerated()), id: \.offset) { _, notice in
                            NoticeRow(model: model, notice: notice)
                        }
                    }
                    .padding(.vertical, DesignTokens.space4)
                }
                .frame(maxHeight: 420)
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("Last \(NotificationHistory.limit) notifications")
                        .foregroundStyle(DesignTokens.textSecondary)
                    Spacer()
                    Button("Clear History") { model.clearNotificationHistory() }
                        .buttonStyle(.plain)
                        .foregroundStyle(DesignTokens.textLink)
                        .accessibilityIdentifier("clear-notification-history")
                }
                .font(DesignTokens.secondaryFont)
                .padding(.horizontal, DesignTokens.space12)
                .padding(.vertical, DesignTokens.space6)
                .separatorAbove()
            }
        }
        .frame(width: 290)
        .onExitCommand { model.shell.showsNotificationHistory = false }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notification-history-popup")
    }
}

/// One notification: the session first, then the project and why, and when.
private struct NoticeRow: View {
    let model: AppModel
    let notice: SavedNotice
    @State private var isHovered = false
    private static let format = ActivityTimeFormat()

    var body: some View {
        let closed = model.noticeIsClosed(notice)
        let detail = "\(notice.project) · \(notice.title)" + (closed ? " · closed" : "")
        Button {
            model.openNotice(notice)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.space6) {
                Image(systemName: "bell")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                VStack(alignment: .leading, spacing: DesignTokens.space2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(notice.sessionTitle)
                            .font(DesignTokens.bodyFont)
                            .foregroundStyle(closed ? DesignTokens.textSecondary : DesignTokens.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: DesignTokens.space6)
                        Text(Self.format.short(notice.date, now: model.time.now().wall))
                            .font(DesignTokens.secondaryFont)
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    Text(detail)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: false, isHovered: isHovered))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .disabled(model.session(notice.session) == nil)
        .help(closed ? "Closed since; a click opens the session" : "Open the session")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("notice-row")
        .accessibilityLabel(notice.sessionTitle)
        .accessibilityValue(detail)
    }
}
