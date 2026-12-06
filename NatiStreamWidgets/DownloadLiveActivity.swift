import ActivityKit
import WidgetKit
import SwiftUI

@available(iOS 16.2, *)
struct DownloadLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DownloadActivityAttributes.self) { context in
            lockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    progressCircle(progress: context.state.progress, size: 36)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(statusText(context.state))
                            .font(.system(size: 12))
                            .foregroundColor(.blue)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {}
                DynamicIslandExpandedRegion(.bottom) {}
            } compactLeading: {
                progressCircle(progress: context.state.progress, size: 20)
            } compactTrailing: {
                Text("\(Int(context.state.progress * 100))%")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.blue)
            } minimal: {
                progressCircle(progress: context.state.progress, size: 16)
            }
        }
    }

    @ViewBuilder
    func lockScreenView(context: ActivityViewContext<DownloadActivityAttributes>) -> some View {
        HStack(spacing: 14) {
            progressCircle(progress: context.state.progress, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(context.attributes.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(statusText(context.state))
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }
            Spacer()
        }
        .padding(16)
        .activityBackgroundTint(.black)
    }

    func progressCircle(progress: Double, size: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(Color.blue.opacity(0.2), lineWidth: size > 30 ? 4 : 2.5)
                .frame(width: size, height: size)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                .stroke(Color.blue, style: StrokeStyle(lineWidth: size > 30 ? 4 : 2.5, lineCap: .round))
                .frame(width: size, height: size)
                .rotationEffect(.degrees(-90))
            if size > 30 {
                Text("\(Int(progress * 100))%")
                    .font(.system(size: size * 0.26, weight: .bold))
                    .foregroundColor(.white)
            }
        }
    }

    func statusText(_ state: DownloadActivityAttributes.ContentState) -> String {
        switch state.status {
        case "converting": return "Conversion en MP4..."
        case "done": return "Termine !"
        case "error": return "Erreur"
        default: return "Telechargement \(Int(state.progress * 100))%"
        }
    }
}
