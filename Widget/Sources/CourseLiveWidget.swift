import ActivityKit
import SwiftUI
import WidgetKit

struct CourseLiveWidget: Widget {
    private let tint = Color(red: 0.72, green: 0.59, blue: 1)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CourseActivity.self) { context in
            CourseLiveCard(context: context)
                .padding(16)
                .activityBackgroundTint(Color(red: 0.12, green: 0.10, blue: 0.19))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    CourseLiveCard(context: context)
                }
            } compactLeading: {
                if context.isStale {
                    Image(systemName: "checkmark")
                } else {
                    Text(context.state.name).lineLimit(1).frame(maxWidth: 82).foregroundStyle(tint)
                }
            } compactTrailing: {
                if !context.isStale {
                    Text(timerInterval: context.state.start...context.state.end, countsDown: true)
                        .monospacedDigit().frame(width: 63)
                }
            } minimal: {
                Image(systemName: context.isStale ? "checkmark" : "book.fill").foregroundStyle(tint)
            }
            .keylineTint(tint)
        }
    }
}

private struct CourseLiveCard: View {
    let context: ActivityViewContext<CourseActivity>
    private var item: CourseActivity.ContentState { context.state }

    var body: some View {
        if context.isStale {
            Label("本节已结束", systemImage: "checkmark.circle").foregroundStyle(.white)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Label(Date() < item.start ? "即将上课" : "上课中", systemImage: "book.fill")
                    Spacer()
                    Text(item.start, style: .time)
                    Text("–")
                    Text(item.end, style: .time)
                }
                .font(.caption.bold()).foregroundStyle(Color(red: 0.78, green: 0.68, blue: 1))
                Text(item.name).font(.headline).lineLimit(1)
                if !item.place.isEmpty {
                    Label(item.place, systemImage: "mappin.and.ellipse").font(.subheadline).lineLimit(1)
                }
                ProgressView(timerInterval: item.start...item.end, countsDown: false) { EmptyView() }
                    currentValueLabel: { EmptyView() }
                    .tint(.purple)
                if let name = item.next, let start = item.nextStart {
                    HStack {
                        Text("下节")
                        Text(start, style: .time)
                        Text(name).lineLimit(1)
                    }.font(.caption).foregroundStyle(.white.opacity(0.75))
                }
            }.foregroundStyle(.white)
        }
    }
}
